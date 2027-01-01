import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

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

/// The index at the end of a long MP4 file, as it comes in.
class _Index {
  _Index(this.start, int length) : bytes = Uint8List(length);

  /// Where it starts in the file.
  final int start;
  final Uint8List bytes;
  int filled = 0;
  bool filling = true;
  var _change = Completer<void>();

  Future<void> get change => _change.future;

  void announce() {
    _change.complete();
    _change = Completer<void>();
  }
}

/// What has been received of a file: its start, and its end when it was read.
class _Held {
  _Held(this.total, this.headers, int capacity)
      : bytes = Uint8List(min(total, capacity));

  final int total;

  /// Its type and version. Without the version, the Windows player doubts that
  /// it still reads the same file, and takes a book again from the start to
  /// reach a bookmark: hundreds of megabytes before the first sound.
  final Map<String, String> headers;
  Uint8List bytes;
  int filled = 0;

  /// The last bytes of the file, where some formats keep their index.
  Uint8List? tail;

  /// Becomes [tail] once complete.
  _Index? index;

  /// Whether a transfer is still adding to it without the player.
  bool filling = false;
  var _change = Completer<void>();

  /// Completes when more has arrived, or no more will.
  Future<void> get change => _change.future;

  void announce() {
    _change.complete();
    _change = Completer<void>();
  }

  void add(int offset, List<int> chunk) {
    final known = filled - offset;
    if (known < 0 || known >= chunk.length) return;
    final end = min(offset + chunk.length, bytes.length);
    if (end <= filled) return;
    bytes.setRange(filled, end, chunk, known);
    filled = end;
    announce();
  }

  void resize(int capacity) {
    final size = max(min(total, capacity), filled);
    if (size == bytes.length) return;
    bytes = Uint8List(size)..setRange(0, filled, bytes);
  }

  /// Enough to play while the server is asked for the rest.
  bool get startsAlone =>
      filled >=
      min(startLength(Uint8List.sublistView(bytes, 0, filled)), total);

  int get weight => bytes.length + (tail?.length ?? 0);
}

/// How much of a file, given its first bytes, lets it play for the few
/// seconds a server takes to send more. The cover comes before the music.
@visibleForTesting
int startLength(Uint8List head) {
  const compressed = 1024 * 1024;
  const lossless = 2 * 1024 * 1024;
  if (head.length < 10) return compressed;
  final tag = String.fromCharCodes(head, 0, 4);
  if (tag.startsWith('ID3')) {
    final size =
        head[6] << 21 | head[7] << 14 | head[8] << 7 | head[9]; // 7 bits each
    return 10 + size + compressed;
  }
  if (tag == 'RIFF' || tag == 'FORM') return lossless;
  if (String.fromCharCodes(head, 4, 8) == 'ftyp') {
    final data = ByteData.sublistView(head);
    var at = 0;
    while (at + 8 <= head.length &&
        String.fromCharCodes(head, at + 4, at + 8) != 'mdat') {
      final size = data.getUint32(at);
      if (size < 8) break;
      at += size;
    }
    return at + compressed;
  }
  if (tag != 'fLaC') return compressed;
  var at = 4;
  while (at + 4 <= head.length) {
    final last = head[at] & 0x80 != 0;
    at += 4 + (head[at + 1] << 16 | head[at + 2] << 8 | head[at + 3]);
    if (last) break;
  }
  return at + lossless;
}

/// Where the index of an MP4 file starts when it comes after the music, told
/// from its first bytes; null for any other file.
@visibleForTesting
int? trailingIndex(Uint8List head, int total) {
  final data = ByteData.sublistView(head);
  for (var at = 0; at + 16 <= head.length;) {
    final name = String.fromCharCodes(head, at + 4, at + 8);
    if (at == 0 && name != 'ftyp' || name == 'moov') return null;
    var size = data.getUint32(at);
    if (size == 1) {
      size = data.getUint32(at + 8) * 0x100000000 + data.getUint32(at + 12);
    }
    if (size < 8) return null;
    at += size;
    if (name == 'mdat') return at < total ? at : null;
  }
  return null;
}

/// A start being fetched ahead of any request from the player.
class _Preparation {
  _Preparation(this.uri);
  final Uri uri;

  /// What it fills, once the server has answered; null when it did not.
  final held = Completer<_Held?>();
  final stopped = Completer<void>();

  void stop() {
    if (!stopped.isCompleted) stopped.complete();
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
  final _files = <Uri, _Held>{};

  /// Starts of other files, oldest first, so they play at once. In memory
  /// only: nothing streamed is written to the disk.
  final _starts = <Uri, _Held>{};
  static const _startsBytes = 64 * 1024 * 1024;

  /// The most read of one file ahead of time, whatever its cover weighs.
  static const _longestStart = 8 * 1024 * 1024;
  static const _longestTail = 2 * 1024 * 1024;

  /// An eighteen hour audiobook has an index of 11 MB, which the player
  /// reads piece by piece before the first sound.
  static const _longestIndex = 16 * 1024 * 1024;

  final _toPrepare = <Uri>[];
  _Preparation? _preparation;
  bool _preparing = false;
  DateTime? _prepareAfter;

  final RelayFetch _fetch;
  final Duration retryDelay;

  static const _lost = {
    HttpStatus.unauthorized,
    HttpStatus.forbidden,
    HttpStatus.notFound,
    HttpStatus.gone,
  };

  /// Told when the server kept refusing a file, or does not have it.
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
    _makeWay(uri);
  }

  void release() {
    _awaited = null;
    if (_answered?.isCompleted == false) _answered!.complete();
  }

  /// Fetches the start of [uris], likely to be played soon, one at a time
  /// and behind anything the player asks for. The latest wishes come first.
  void prepare(Iterable<Uri> uris) {
    final wanted = [
      for (final uri in uris)
        if (!_files.containsKey(uri) &&
            !_starts.containsKey(uri) &&
            uri != _preparation?.uri)
          uri,
    ];
    if (wanted.isEmpty) return;
    _toPrepare
      ..removeWhere(wanted.contains)
      ..insertAll(0, wanted);
    if (_toPrepare.length > 8) _toPrepare.removeRange(8, _toPrepare.length);
    if (!_preparing) unawaited(_prepareAll());
  }

  Future<void> _prepareAll() async {
    _preparing = true;
    try {
      while (_toPrepare.isNotEmpty) {
        while (_awaited != null) {
          await _answered?.future;
        }
        if (_prepareAfter?.isAfter(DateTime.now()) ?? false) {
          _toPrepare.clear();
        }
        if (_toPrepare.isEmpty) return;
        final uri = _toPrepare.removeAt(0);
        if (_files.containsKey(uri) || _starts.containsKey(uri)) continue;
        final preparation = _preparation = _Preparation(uri);
        try {
          await _prepare(preparation);
        } finally {
          if (!preparation.held.isCompleted) preparation.held.complete();
          _preparation = null;
        }
      }
    } finally {
      _preparing = false;
    }
  }

  Future<void> _prepare(_Preparation preparation) async {
    final uri = preparation.uri;
    final answer =
        await _askOnce(uri, 'bytes=0-${_longestStart - 1}', preparation);
    if (answer == null) return;
    final total = _totalOf(answer);
    if (answer.firstByte != 0 || total <= 0) {
      await StreamIterator(answer.body).cancel();
      return;
    }
    final held = _Held(total, _lasting(answer), _longestStart);
    final filling = _fill(uri, held, StreamIterator(answer.body), 0,
        stopped: preparation.stopped.future);
    preparation.held.complete(held);
    await filling;
    if (!held.startsAlone) return;
    if (!_files.containsKey(uri)) _keepStart(uri, held);
    final index =
        trailingIndex(Uint8List.sublistView(held.bytes, 0, held.filled), total);
    // Players read from a little before it.
    final from = index == null ? total : max(0, index - 64 * 1024);
    if (held.tail != null || from == total || total - from > _longestIndex) {
      return;
    }
    if (held.index != null) return;
    // The player may come for it meanwhile, and reads it as it arrives.
    final end = held.index = _Index(from, total - from);
    await _fillIndex(held, end, (range) => _askOnce(uri, range, preparation),
        stopped: preparation.stopped.future);
    // The start kept meanwhile is a copy.
    if (held.tail != null) _starts[uri]?.tail = held.tail;
  }

  /// One attempt, given up as soon as the player needs the server.
  Future<RelayAnswer?> _askOnce(
    Uri uri,
    String range,
    _Preparation preparation,
  ) async {
    final previous = _turn;
    final done = Completer<void>();
    _turn = done.future;
    final stopped = preparation.stopped.future;
    try {
      await Future.any([previous, stopped]);
      if (preparation.stopped.isCompleted) return null;
      final asked = _fetch(uri, range);
      final answer =
          await Future.any<RelayAnswer?>([asked, stopped.then((_) => null)]);
      if (answer == null) {
        unawaited(asked.then<void>((late) => StreamIterator(late.body).cancel(),
            onError: (_) {}));
        return null;
      }
      if (answer.status < 400) return answer;
      await StreamIterator(answer.body).cancel();
      if (answer.status >= 500 || answer.status == HttpStatus.tooManyRequests) {
        _restPreparing();
      }
    } on IOException {
      _restPreparing();
    } on TimeoutException {
      _restPreparing();
    } finally {
      unawaited(previous.whenComplete(done.complete));
    }
    return null;
  }

  /// A server in trouble is only asked for what is played.
  void _restPreparing() =>
      _prepareAfter = DateTime.now().add(const Duration(minutes: 2));

  /// Puts off preparing any file but [uri].
  void _makeWay(Uri uri) {
    final preparation = _preparation;
    if (preparation == null ||
        preparation.uri == uri ||
        preparation.stopped.isCompleted) {
      return;
    }
    preparation.stop();
    _toPrepare.insert(0, preparation.uri);
  }

  /// Reads on without the player, until [held] can start by itself.
  Future<void> _fill(
    Uri uri,
    _Held held,
    StreamIterator<List<int>> chunks,
    int at, {
    Future<void>? stopped,
  }) async {
    held.filling = true;
    unawaited(stopped?.then((_) => chunks.cancel()));
    try {
      while (!held.startsAlone &&
          held.filled < held.bytes.length &&
          await chunks.moveNext().timeout(const Duration(seconds: 15))) {
        held.add(at, chunks.current);
        at += chunks.current.length;
      }
    } on IOException {
      // The player will ask for the rest.
    } on TimeoutException {
      // Same.
    } finally {
      held
        ..filling = false
        ..announce();
      unawaited(chunks.cancel());
    }
  }

  /// Null once the server refused too often, or when [cancelled].
  Future<RelayAnswer?> open(
    Uri uri, {
    String? range,
    bool Function()? cancelled,
  }) async {
    final stop = cancelled ?? () => false;
    final preparation = _preparation;
    final prepared =
        preparation?.uri == uri ? await preparation!.held.future : null;
    final held = _files[uri] ?? prepared ?? _starts.remove(uri);
    if (held != null) {
      _keepFile(uri, held);
      _wantIndex(uri, held, range);
    }
    final kept = _fromMemory(held, range);
    if (kept != null) {
      return RelayAnswer(
        status: kept.status,
        length: kept.length,
        headers: kept.headers,
        body: _whole(uri, kept, stop, held, fromMemory: true),
      );
    }
    final answered = _answered;
    if (uri != _awaited && answered != null) {
      await answered.future
          .timeout(const Duration(seconds: 15), onTimeout: () {});
    }
    final answer = await _ask(uri, range, stop);
    if (answer == null) {
      if (uri == _awaited) release();
      return null;
    }
    return RelayAnswer(
      status: answer.status,
      length: answer.length,
      headers: answer.headers,
      body: _whole(uri, answer, stop, _keep(uri, answer)),
    );
  }

  /// Has a long index fetched whole, in one request, the first time the player
  /// reads from it; that and later reads are answered as it comes in.
  void _wantIndex(Uri uri, _Held held, String? range) {
    if (held.tail != null || held.index != null) return;
    final first = int.tryParse(
        RegExp(r'^bytes=(\d+)-').firstMatch(range ?? '')?[1] ?? '');
    final at = trailingIndex(
        Uint8List.sublistView(held.bytes, 0, held.filled), held.total);
    if (first == null || at == null) return;
    final start = max(0, at - 64 * 1024);
    final length = held.total - start;
    if (first < start || length <= _longestTail || length > _longestIndex) {
      return;
    }
    final index = held.index = _Index(start, length);
    unawaited(
        _fillIndex(held, index, (range) => _ask(uri, range, () => false)));
  }

  Future<void> _fillIndex(
    _Held held,
    _Index index,
    Future<RelayAnswer?> Function(String range) ask, {
    Future<void>? stopped,
  }) async {
    StreamIterator<List<int>>? chunks;
    try {
      final answer = await ask('bytes=${index.start}-${held.total - 1}');
      if (answer == null) return;
      final body = chunks = StreamIterator(answer.body);
      unawaited(stopped?.then((_) => body.cancel()));
      if (answer.firstByte != index.start || _totalOf(answer) != held.total) {
        return;
      }
      while (index.filled < index.bytes.length &&
          await chunks.moveNext().timeout(const Duration(seconds: 15))) {
        final chunk = chunks.current;
        final length = min(chunk.length, index.bytes.length - index.filled);
        index.bytes.setRange(index.filled, index.filled + length, chunk);
        index.filled += length;
        index.announce();
      }
      if (index.filled == index.bytes.length) held.tail = index.bytes;
    } on IOException {
      // Whoever reads it asks for the rest.
    } on TimeoutException {
      // Same.
    } finally {
      held.index = null;
      index
        ..filling = false
        ..announce();
      unawaited(chunks?.cancel());
    }
  }

  static Map<String, String> _lasting(RelayAnswer answer) => {
        for (final name in const ['content-type', 'last-modified', 'etag'])
          if (answer.headers[name] case final value?) name: value,
      };

  static int _totalOf(RelayAnswer answer) => answer.status == HttpStatus.ok
      ? answer.length
      : int.tryParse(answer.headers['content-range']?.split('/').last ?? '') ??
          -1;

  _Held? _keep(Uri uri, RelayAnswer answer) {
    final known = _files[uri];
    final total = _totalOf(answer);
    if (known != null && (total <= 0 || total == known.total)) return known;
    // Replaced on the server: what was received belongs to another file.
    _files.remove(uri);
    if (answer.firstByte != 0 || total <= 0) return null;
    final held = _Held(total, _lasting(answer), 0);
    _keepFile(uri, held);
    return held;
  }

  void _keepFile(Uri uri, _Held held) {
    held.resize(held.total > _keptBytes ? _longestStart : _keptBytes);
    if (_files[uri] == held) return;
    while (_files.length >= _keptFiles) {
      final old = _files.keys.firstWhere((other) => other != _awaited,
          orElse: () => _files.keys.first);
      _keepStart(old, _files.remove(old)!);
    }
    _files[uri] = held;
  }

  void _keepStart(Uri uri, _Held held) {
    if (held.filling || !held.startsAlone) return;
    // A copy: the player may still be reading the whole file.
    final head = Uint8List.sublistView(held.bytes, 0, held.filled);
    final length = min(startLength(head), held.filled);
    _starts.remove(uri);
    _starts[uri] = _Held(held.total, held.headers, length)
      ..add(0, Uint8List.sublistView(head, 0, length))
      ..tail = held.tail;
    var weight = _starts.values.fold(0, (sum, start) => sum + start.weight);
    while (weight > _startsBytes) {
      weight -= _starts.remove(_starts.keys.first)!.weight;
    }
  }

  /// Answers from memory; what it lacks is then asked for like the rest of a
  /// transfer cut short.
  RelayAnswer? _fromMemory(_Held? held, String? range) {
    final asked =
        RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(range ?? 'bytes=0-');
    if (held == null || asked == null) return null;
    final total = held.total;
    final first = int.parse(asked[1]!);
    final last = min(int.tryParse(asked[2]!) ?? total - 1, total - 1);
    if (last < first) return null;
    final tail = held.tail;
    final tailStart = total - (tail?.length ?? 0);
    final inTail = tail != null && first >= tailStart;
    final index = held.index;
    final inIndex = !inTail && index != null && first >= index.start;
    if (!inTail &&
        !inIndex &&
        first >= held.filled &&
        !(held.filling && first == 0)) {
      return null;
    }
    return RelayAnswer(
      status: range == null ? HttpStatus.ok : HttpStatus.partialContent,
      length: last - first + 1,
      headers: {
        ...held.headers,
        'accept-ranges': 'bytes',
        if (range != null) 'content-range': 'bytes $first-$last/$total',
      },
      body: inTail
          ? Stream.value(Uint8List.sublistView(
              tail, first - tailStart, last - tailStart + 1))
          : inIndex
              ? _readIndex(index, first, last)
              : _read(held, first, last),
    );
  }

  Stream<List<int>> _readIndex(_Index index, int first, int last) async* {
    for (var at = first - index.start; at <= last - index.start;) {
      final end = min(last - index.start + 1, index.filled);
      if (end > at) {
        yield Uint8List.sublistView(index.bytes, at, end);
        at = end;
      } else if (index.filling) {
        await index.change;
      } else {
        return;
      }
    }
  }

  Stream<List<int>> _read(_Held held, int first, int last) async* {
    const step = 64 * 1024;
    // Given the start of an MP3 all at once, the Windows player waits for the
    // next bytes before playing it; at a steady pace it plays right away.
    final paced = first == 0 && held.filled < held.total;
    for (var at = first; at <= last;) {
      final end = min(min(at + step, last + 1), held.filled);
      if (end > at) {
        yield Uint8List.sublistView(held.bytes, at, end);
        at = end;
        if (paced) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      } else if (held.filling) {
        await held.change;
      } else {
        return;
      }
    }
  }

  Stream<List<int>> _whole(
    Uri uri,
    RelayAnswer answer,
    bool Function() cancelled,
    _Held? held, {
    bool fromMemory = false,
  }) async* {
    final first = answer.firstByte;
    final length = answer.length;
    // The end of the file is worth keeping: players read it before the start.
    final tail = !fromMemory &&
            held != null &&
            held.tail == null &&
            first != null &&
            first > 0 &&
            length <= _longestTail &&
            first + length == held.total
        ? BytesBuilder()
        : null;
    var part = answer;
    var sent = 0;
    while (true) {
      final before = sent;
      final chunks = StreamIterator(part.body);
      var left = true;
      try {
        while (await chunks.moveNext()) {
          final chunk = chunks.current;
          if (first != null) held?.add(first + sent, chunk);
          tail?.add(chunk);
          sent += chunk.length;
          yield chunk;
        }
        left = false;
      } on IOException {
        left = false; // Resumed below.
      } finally {
        // The player left, often to read the end of the file and come back:
        // the start is completed meanwhile rather than asked for again.
        final fromServer = !fromMemory || part != answer;
        if (left &&
            fromServer &&
            held != null &&
            first == 0 &&
            !held.filling &&
            held.filled == sent &&
            !held.startsAlone) {
          unawaited(_fill(uri, held, chunks, sent));
        } else {
          unawaited(chunks.cancel());
        }
      }
      if (tail != null && sent == length) held!.tail = tail.takeBytes();
      if (length < 0 || sent >= length || first == null || cancelled()) return;
      final rest = await _ask(
          uri, 'bytes=${first + sent}-${first + length - 1}', cancelled);
      if (rest == null) return;
      final total = _totalOf(rest);
      final replaced = held != null && total > 0 && total != held.total;
      if (replaced && _files[uri] == held) _files.remove(uri);
      if (replaced ||
          rest.firstByte != first + sent ||
          // Nothing came through last time either.
          (sent == before && part != answer)) {
        unawaited(StreamIterator(rest.body).cancel());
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
    _makeWay(uri);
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
          // Asking again would not help, and the Windows player says nothing
          // of it: it would seem to load forever.
          if (_lost.contains(answer.status) && !cancelled()) {
            onRefused?.call(uri);
          }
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
