import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/services/stream_relay.dart';

void main() {
  final content = List.generate(1000, (index) => index % 251);
  final asked = <(String, String?)>[];
  final refused = <Uri>[];
  var open = 0;
  var most = 0;
  late RelayAnswer Function(int count, int from) answer;
  late PatientFetcher fetcher;

  Uri file(String name) => Uri.parse('https://music.example/$name.flac');

  RelayAnswer part(int from, {int? cutAfter}) => RelayAnswer(
        status: from == 0 ? 200 : 206,
        length: content.length - from,
        headers: {
          if (from > 0) 'content-range': 'bytes $from-999/1000',
        },
        body: () async* {
          if (cutAfter == null) {
            yield content.sublist(from);
          } else {
            yield content.sublist(from, from + cutAfter);
            throw const HttpException('cut');
          }
        }(),
      );

  setUp(() {
    asked.clear();
    refused.clear();
    open = most = 0;
    answer = (_, from) => part(from);
    fetcher = PatientFetcher(
      (uri, range) async {
        asked.add((uri.pathSegments.last, range));
        if (++open > most) most = open;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        open--;
        final from = RegExp(r'bytes=(\d+)-').firstMatch(range ?? '')?[1];
        return answer(asked.length, int.parse(from ?? '0'));
      },
      retryDelay: const Duration(milliseconds: 1),
      onRefused: refused.add,
    );
  });

  Future<List<int>> read(RelayAnswer? answer) async =>
      [await for (final chunk in answer!.body) ...chunk];

  test('reports at once a file that is gone or forbidden', () async {
    for (final status in [401, 403, 404, 410]) {
      asked.clear();
      refused.clear();
      answer =
          (_, __) => RelayAnswer(status: status, body: const Stream.empty());
      expect((await fetcher.open(file('a')))!.status, status);
      expect(asked, hasLength(1));
      expect(refused, [file('a')]);
    }
    // Out of range is an answer to the player, not a missing file.
    refused.clear();
    answer = (_, __) => const RelayAnswer(status: 416, body: Stream.empty());
    await fetcher.open(file('a'), range: 'bytes=5000-');
    expect(refused, isEmpty);
  });

  test('asks again when refused', () async {
    answer = (count, from) => count < 3
        ? const RelayAnswer(status: 500, body: Stream.empty())
        : part(from);
    expect(await read(await fetcher.open(file('a'))), content);
    expect(asked, hasLength(3));
    expect(refused, isEmpty);
  });

  test('gives up, says so, then stops insisting', () async {
    answer = (_, __) => const RelayAnswer(status: 503, body: Stream.empty());
    expect(await fetcher.open(file('a')), isNull);
    expect(refused, [file('a')]);
    final before = asked.length;
    expect(await fetcher.open(file('b')), isNull);
    expect(asked.length, before + 1);
  });

  test('does not repeat what the server says for good', () async {
    answer = (_, __) => const RelayAnswer(status: 404, body: Stream.empty());
    expect((await fetcher.open(file('a')))?.status, 404);
    expect(asked, hasLength(1));
  });

  test('resumes a transfer cut short', () async {
    answer = (count, from) => part(from, cutAfter: count < 3 ? 100 : null);
    expect(await read(await fetcher.open(file('a'), range: 'bytes=200-')),
        content.sublist(200));
    expect([for (final request in asked) request.$2],
        ['bytes=200-', 'bytes=300-999', 'bytes=400-999']);
  });

  test('does not ask twice for what it received', () async {
    await read(await fetcher.open(file('a')));
    final again = await fetcher.open(file('a'), range: 'bytes=300-499');
    expect((again!.status, again.length), (206, 200));
    expect(again.headers['content-range'], 'bytes 300-499/1000');
    expect(await read(again), content.sublist(300, 500));
    expect(await read(await fetcher.open(file('a'))), content);
    expect(asked, hasLength(1));
  });

  test('completes what it holds from the server', () async {
    answer = (count, from) => count == 1
        ? part(from, cutAfter: 400)
        : count == 2
            ? const RelayAnswer(status: 404, body: Stream.empty())
            : part(from);
    expect(await read(await fetcher.open(file('a'))), hasLength(400));
    expect(await read(await fetcher.open(file('a'), range: 'bytes=100-')),
        content.sublist(100));
    expect(asked.last.$2, 'bytes=400-999');
  });

  test('stops when nothing comes any more', () async {
    answer = (_, from) => part(from, cutAfter: 0);
    expect(await read(await fetcher.open(file('a'))), isEmpty);
    expect(asked.length, lessThan(5));
  });

  test('asks one at a time, starting with the awaited track', () async {
    fetcher.prioritize(file('wanted'));
    final others = [fetcher.open(file('a')), fetcher.open(file('b'))];
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await fetcher.open(file('wanted'));
    expect(asked, hasLength(1));
    fetcher.release();
    await Future.wait(others);
    expect([for (final request in asked) request.$1],
        ['wanted.flac', 'a.flac', 'b.flac']);
    expect(most, 1);
  });

  test('plays a prepared track without asking again for its start', () async {
    fetcher.prepare([file('a')]);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(asked, hasLength(1));
    fetcher.prioritize(file('a'));
    expect(
        await read(await fetcher.open(file('a'), range: 'bytes=0-')), content);
    expect(asked, hasLength(1));
  });

  test('joins a start already being fetched', () async {
    fetcher.prepare([file('a')]);
    fetcher.prioritize(file('a'));
    fetcher.release();
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(await read(await fetcher.open(file('a'))), content);
    expect(asked, hasLength(1));
  });

  test('puts preparing off for the track asked for', () async {
    fetcher.prepare([file('later')]);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    fetcher.prioritize(file('now'));
    expect(await read(await fetcher.open(file('now'))), content);
    expect(asked.where((request) => request.$1 == 'later.flac'), hasLength(1));
    fetcher.release();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(await read(await fetcher.open(file('later'))), content);
    expect([for (final request in asked) request.$1],
        ['later.flac', 'now.flac', 'later.flac']);
  });

  test('stops preparing when the server refuses, without an alarm', () async {
    answer = (_, __) => const RelayAnswer(status: 503, body: Stream.empty());
    fetcher.prepare([file('a'), file('b')]);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(asked, hasLength(1));
    expect(refused, isEmpty);
  });

  test('completes the start when the player leaves for the end', () async {
    answer = (count, from) => RelayAnswer(
          status: from == 0 ? 200 : 206,
          length: content.length - from,
          headers: {if (from > 0) 'content-range': 'bytes $from-999/1000'},
          body: () async* {
            for (var at = from; at < content.length; at += 100) {
              yield content.sublist(at, at + 100);
              await Future<void>.delayed(const Duration(milliseconds: 1));
            }
          }(),
        );
    final start = await fetcher.open(file('a'), range: 'bytes=0-');
    await start!.body.first;
    expect(await read(await fetcher.open(file('a'), range: 'bytes=900-')),
        content.sublist(900));
    expect(await read(await fetcher.open(file('a'))), content);
    expect(await read(await fetcher.open(file('a'), range: 'bytes=900-')),
        content.sublist(900));
    expect(asked, hasLength(2));
  });

  test('counts the cover out of the start of a file', () {
    const second = 1024 * 1024;
    expect(startLength(Uint8List(100)), second);
    final mp3 = Uint8List(20)
      ..setAll(0, [...'ID3'.codeUnits, 4, 0, 0, 0, 1, 0, 0]);
    expect(startLength(mp3), 10 + (1 << 14) + second);
    final flac = Uint8List(100)
      ..setAll(0, [...'fLaC'.codeUnits, 0, 0, 0, 34])
      ..setAll(42, [0x86, 0x10, 0, 0]);
    expect(startLength(flac), 46 + 0x100000 + 2 * second);
  });

  test('finds the index of an MP4 file after its music', () {
    Uint8List atoms(List<(String, int)> list) {
      final bytes = Uint8List(64);
      var at = 0;
      for (final (name, size) in list) {
        ByteData.sublistView(bytes).setUint32(at, size);
        bytes.setAll(at + 4, name.codeUnits);
        at += size;
      }
      return bytes;
    }

    expect(trailingIndex(atoms([('ftyp', 16), ('mdat', 900)]), 1000), 916);
    expect(
        trailingIndex(atoms([('ftyp', 16), ('moov', 24), ('mdat', 900)]), 1000),
        isNull);
    expect(trailingIndex(Uint8List(64), 1000), isNull);
  });

  group('a long index at the end of an audiobook', () {
    // ftyp, then the sound, then an index of 3 MB.
    const indexAt = 1024 * 1024;
    const total = 4 * 1024 * 1024;
    final book = Uint8List(total);
    for (var i = 0; i < total; i++) {
      book[i] = i % 251;
    }
    book.setAll(0, [0, 0, 0, 16, ...'ftyp'.codeUnits]);
    ByteData.sublistView(book).setUint32(16, indexAt - 16);
    book.setAll(20, 'mdat'.codeUnits);
    ByteData.sublistView(book).setUint32(indexAt, total - indexAt);
    book.setAll(indexAt + 4, 'moov'.codeUnits);

    /// [cutAfter] ends the first transfer of the index early.
    PatientFetcher server({int? cutAfter}) {
      var cut = cutAfter;
      return PatientFetcher((uri, range) async {
        asked.add((uri.pathSegments.last, range));
        final bounds = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(range ?? '');
        final from = int.parse(bounds?[1] ?? '0');
        final to = int.tryParse(bounds?[2] ?? '') ?? total - 1;
        final stop = cut != null && from > 0 ? from + cut! : null;
        if (stop != null) cut = null;
        return RelayAnswer(
          status: 206,
          length: to - from + 1,
          headers: {
            'content-range': 'bytes $from-$to/$total',
            'etag': '"v1"',
          },
          body: () async* {
            for (var at = from; at <= to; at += 65536) {
              if (stop != null && at >= stop) throw const HttpException('cut');
              await Future<void>.delayed(Duration.zero);
              yield Uint8List.sublistView(
                  book, at, at + 65536 > to ? to + 1 : at + 65536);
            }
          }(),
        );
      }, retryDelay: const Duration(milliseconds: 1));
    }

    final uri = Uri.parse('https://music.example/book.m4b');

    test('is fetched once, however often the player reads it', () async {
      final relay = server();
      await read(await relay.open(uri, range: 'bytes=0-65535'));
      asked.clear();
      // Reads that overlap, the second while the index is still coming in.
      final reads = await Future.wait([
        for (final from in [indexAt, indexAt + 500000, total - 1000])
          relay.open(uri, range: 'bytes=$from-').then(read),
      ]);
      expect(reads[0], book.sublist(indexAt));
      expect(reads[1], book.sublist(indexAt + 500000));
      expect(reads[2], book.sublist(total - 1000));
      await read(await relay.open(uri, range: 'bytes=$indexAt-'));
      expect(asked, [('book.m4b', 'bytes=${indexAt - 65536}-${total - 1}')]);
    });

    test('is shared with a player that comes while it is being prepared',
        () async {
      final relay = server()..prepare([uri]);
      await Future<void>.delayed(Duration.zero);
      final start = await relay.open(uri, range: 'bytes=0-');
      // Without it the Windows player reads a book from the start again.
      expect(start!.headers['etag'], '"v1"');
      final end = await relay.open(uri, range: 'bytes=$indexAt-');
      expect(end!.headers['etag'], '"v1"');
      expect(await read(end), book.sublist(indexAt));
      expect(asked.where((one) => one.$2!.endsWith('-${total - 1}')),
          hasLength(1));
    });

    test('is completed when its transfer is cut short', () async {
      final relay = server(cutAfter: 200000);
      await read(await relay.open(uri, range: 'bytes=0-65535'));
      expect(await read(await relay.open(uri, range: 'bytes=$indexAt-')),
          book.sublist(indexAt));
    });
  });
}
