import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// What a server answered: enough of it to pass on to the player.
class RelayAnswer {
  const RelayAnswer({
    required this.status,
    required this.body,
    this.length = -1,
    this.headers = const {},
  });

  final int status;

  /// Bytes announced, or -1.
  final int length;
  final Map<String, String> headers;
  final Stream<List<int>> body;

  /// Where the body starts in the file; null when that cannot be told.
  int? get firstByte {
    if (status == HttpStatus.ok) return 0;
    if (status != HttpStatus.partialContent) return null;
    final match =
        RegExp(r'^bytes (\d+)-').firstMatch(headers['content-range'] ?? '');
    return match == null ? null : int.parse(match[1]!);
  }
}

/// The start of a file, as far as it has been received.
class _Head {
  _Head(this.bytes, this.type);
  final Uint8List bytes;
  final String? type;
  int filled = 0;

  void add(int offset, List<int> chunk) {
    final known = filled - offset;
    if (known < 0 || known >= chunk.length) return;
    final end = min(offset + chunk.length, bytes.length);
    bytes.setRange(filled, end, chunk, known);
    filled = end;
  }
}

typedef RelayFetch = Future<RelayAnswer> Function(Uri uri, String? range);

/// Asks a server for files the careful way: one request at a time, starting
/// with the track being waited for, again when refused, and on from where a
/// transfer was cut short.
class PatientFetcher {
  PatientFetcher(
    this._fetch, {
    this.retryDelay = const Duration(milliseconds: 500),
    this.onRefused,
  });

  static const _attempts = 5;

  /// The player asks again for what it was just sent, and each request may
  /// cost seconds: the playing and the next file stay in memory.
  static const _keptFiles = 2;
  static const _keptBytes = 48 * 1024 * 1024;
  final _heads = <Uri, _Head>{};

  final RelayFetch _fetch;
  final Duration retryDelay;

  /// Told when the server kept refusing a file.
  void Function(Uri uri)? onRefused;
  Future<void> _turn = Future.value();
  Uri? _awaited;
  Completer<void>? _answered;
  DateTime? _refusedAt;

  /// Makes every other file wait until [uri] plays, or [release] is called.
  void prioritize(Uri uri) {
    release();
    _awaited = uri;
    _answered = Completer<void>();
  }

  void release() {
    _awaited = null;
    if (_answered?.isCompleted == false) _answered!.complete();
  }

  /// Null once the server refused too often, or when [cancelled].
  Future<RelayAnswer?> open(
    Uri uri, {
    String? range,
    bool Function()? cancelled,
  }) async {
    final kept = _fromHead(uri, range);
    if (kept != null) {
      return RelayAnswer(
        status: kept.status,
        length: kept.length,
        headers: kept.headers,
        body: _whole(uri, kept, cancelled ?? () => false),
      );
    }
    final answered = _answered;
    if (uri != _awaited && answered != null) {
      await answered.future
          .timeout(const Duration(seconds: 15), onTimeout: () {});
    }
    final answer = await _ask(uri, range, cancelled ?? () => false);
    if (answer == null) {
      if (uri == _awaited) release();
      return null;
    }
    _keep(uri, answer);
    return RelayAnswer(
      status: answer.status,
      length: answer.length,
      headers: answer.headers,
      body: _whole(uri, answer, cancelled ?? () => false),
    );
  }

  void _keep(Uri uri, RelayAnswer answer) {
    if (answer.firstByte != 0 || _heads.containsKey(uri)) return;
    final total = answer.status == HttpStatus.ok
        ? answer.length
        : int.tryParse(
                answer.headers['content-range']?.split('/').last ?? '') ??
            -1;
    if (total <= 0 || total > _keptBytes) return;
    while (_heads.length >= _keptFiles) {
      _heads.remove(_heads.keys.firstWhere((other) => other != _awaited,
          orElse: () => _heads.keys.first));
    }
    _heads[uri] = _Head(Uint8List(total), answer.headers['content-type']);
  }

  /// Answers from memory; what it lacks is then asked for like the rest of a
  /// transfer cut short.
  RelayAnswer? _fromHead(Uri uri, String? range) {
    final head = _heads[uri];
    final asked =
        RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(range ?? 'bytes=0-');
    if (head == null || asked == null) return null;
    final total = head.bytes.length;
    final first = int.parse(asked[1]!);
    final last = min(int.tryParse(asked[2]!) ?? total - 1, total - 1);
    if (first >= head.filled || last < first) return null;
    return RelayAnswer(
      status: range == null ? HttpStatus.ok : HttpStatus.partialContent,
      length: last - first + 1,
      headers: {
        if (head.type != null) 'content-type': head.type!,
        'accept-ranges': 'bytes',
        if (range != null) 'content-range': 'bytes $first-$last/$total',
      },
      body: () async* {
        const step = 64 * 1024;
        for (var at = first; at <= last && at < head.filled;) {
          final end = min(min(at + step, last + 1), head.filled);
          yield Uint8List.sublistView(head.bytes, at, end);
          at = end;
        }
      }(),
    );
  }

  Stream<List<int>> _whole(
    Uri uri,
    RelayAnswer answer,
    bool Function() cancelled,
  ) async* {
    final first = answer.firstByte;
    final length = answer.length;
    var part = answer;
    var sent = 0;
    while (true) {
      final before = sent;
      try {
        await for (final chunk in part.body) {
          if (first != null) _heads[uri]?.add(first + sent, chunk);
          sent += chunk.length;
          yield chunk;
        }
      } on IOException {
        // Resumed below.
      }
      if (length < 0 || sent >= length || first == null || cancelled()) return;
      final rest = await _ask(
          uri, 'bytes=${first + sent}-${first + length - 1}', cancelled);
      if (rest == null ||
          rest.firstByte != first + sent ||
          // Nothing came through last time either.
          (sent == before && part != answer)) {
        return;
      }
      part = rest;
    }
  }

  Future<RelayAnswer?> _ask(
    Uri uri,
    String? range,
    bool Function() cancelled,
  ) async {
    // The player insists too: once the server has refused everything, one
    // attempt each time is enough until it recovers.
    final refusedAt = _refusedAt;
    final attempts = refusedAt != null &&
            DateTime.now().difference(refusedAt) < const Duration(seconds: 30)
        ? 1
        : _attempts;
    for (var attempt = 0; attempt < attempts; attempt++) {
      if (attempt > 0) await Future<void>.delayed(retryDelay * attempt);
      if (cancelled()) return null;
      final previous = _turn;
      final done = Completer<void>();
      _turn = done.future;
      await previous;
      try {
        final answer = await _fetch(uri, range);
        if (answer.status < 500 &&
            answer.status != HttpStatus.tooManyRequests) {
          _refusedAt = null;
          return answer;
        }
        await answer.body.drain<void>();
      } on IOException {
        // Refused or dropped.
      } on TimeoutException {
        // Same.
      } finally {
        done.complete();
      }
    }
    if (cancelled()) return null;
    _refusedAt = DateTime.now();
    onRefused?.call(uri);
    return null;
  }
}

/// Stands between the Windows player and the servers.
///
/// That player opens several tracks of a queue at once and gives up on the
/// first refusal, then plays another track instead. Home servers often refuse
/// simultaneous requests: a [PatientFetcher] smooths both out.
///
/// It only answers this computer, for addresses it handed out itself.
class StreamRelay {
  StreamRelay(this._headersFor);

  final Map<String, String> Function(Uri uri) _headersFor;
  late final PatientFetcher fetcher = PatientFetcher(_fetch);
  final HttpClient _client = HttpClient()
    ..autoUncompress = false
    ..connectionTimeout = const Duration(seconds: 10);
  final _token = [
    for (var i = 0; i < 16; i++)
      Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  final _uris = <Uri>[];
  final _indexes = <Uri, int>{};
  HttpServer? _server;

  Future<void> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen((request) => unawaited(_serve(request)));
  }

  Future<void> close() async {
    _client.close(force: true);
    await _server?.close(force: true);
  }

  /// The local address that plays [uri]; [uri] itself when not started.
  Uri addressOf(Uri uri) {
    final server = _server;
    if (server == null || !uri.isScheme('http') && !uri.isScheme('https')) {
      return uri;
    }
    final index = _indexes.putIfAbsent(uri, () {
      _uris.add(uri);
      return _uris.length - 1;
    });
    return Uri(
      scheme: 'http',
      host: server.address.address,
      port: server.port,
      // The player recognises some formats by their extension.
      pathSegments: [_token, '$index${p.extension(uri.path).toLowerCase()}'],
    );
  }

  Future<RelayAnswer> _fetch(Uri uri, String? range) async {
    final request = await _client.getUrl(uri);
    _headersFor(uri).forEach(request.headers.set);
    if (range != null) request.headers.set('range', range);
    final response = await request.close().timeout(const Duration(seconds: 15));
    return RelayAnswer(
      status: response.statusCode,
      length: response.contentLength,
      headers: {
        for (final name in const [
          'content-type',
          'content-range',
          'accept-ranges',
          'last-modified',
          'etag',
        ])
          if (response.headers.value(name) case final value?) name: value,
      },
      body: response,
    );
  }

  Uri? _requested(HttpRequest request) {
    final segments = request.uri.pathSegments;
    if (request.method != 'GET' ||
        segments.length != 2 ||
        segments.first != _token) {
      return null;
    }
    final index = int.tryParse(p.basenameWithoutExtension(segments.last));
    return index == null || index < 0 || index >= _uris.length
        ? null
        : _uris[index];
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    var gone = false;
    unawaited(response.done.then((_) {}, onError: (_) {}).whenComplete(() {
      gone = true;
    }));
    try {
      final uri = _requested(request);
      final answer = uri == null
          ? null
          : await fetcher.open(uri,
              range: request.headers.value('range'), cancelled: () => gone);
      if (answer == null) {
        response.statusCode =
            uri == null ? HttpStatus.notFound : HttpStatus.badGateway;
        await response.close();
        return;
      }
      response.statusCode = answer.status;
      answer.headers.forEach(response.headers.set);
      response.contentLength = answer.length;
      response.bufferOutput = false;
      await for (final chunk in answer.body) {
        if (gone) return;
        response.add(chunk);
        await response.flush();
      }
      await response.close();
    } catch (error) {
      // Mostly the player closing a transfer it no longer needs.
      if (!gone) debugPrint('Stream relay: ${error.runtimeType}');
    }
  }
}
