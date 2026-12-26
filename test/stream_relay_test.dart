import 'dart:async';
import 'dart:io';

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
}
