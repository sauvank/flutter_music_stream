import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/models/book_guide.dart';
import 'package:music_reader_app/models/music_track.dart';
import 'package:music_reader_app/services/book_guide_service.dart';

void main() {
  test('nothing later than the position is given away', () {
    final guide = BookGuide.parse(_source);
    expect(guide.at(0).isEmpty, isTrue);

    final early = guide.at(1500);
    expect(early.story, isNull);
    expect(early.recaps.map((item) => item.chapter), [1]);
    expect(early.characters.single.state.name, 'La voix');

    final late = guide.at(9000);
    expect(late.story?.text, 'Tout.');
    expect(late.recaps.map((item) => item.chapter), [2, 1]);
    expect(late.characters.single.state.name, 'Anna');
    expect(guide.revisionAt(1500), isNot(guide.revisionAt(9000)));
  });

  test('an unknown format is refused', () {
    expect(() => BookGuide.parse('{"version": 2}'), throwsFormatException);
  });

  test('the address follows the server file, even of a downloaded copy', () {
    Uri? address(String uri, [String? source]) =>
        BookGuideService.addressOf(MusicTrack(
          id: 'x',
          title: 'x',
          uri: uri,
          sourceUri: source,
          addedAt: DateTime.utc(2026),
        ));
    const remote = 'https://example.com/dav/Mon%20Livre%20%5B1.1%5D.m4b';
    const guide = 'https://example.com/dav/Mon%20Livre%20%5B1.1%5D.guide.json';
    expect(address(remote).toString(), guide);
    expect(address('file:///music/a.m4b', remote).toString(), guide);
    expect(address('file:///music/a.m4b'), isNull);
    expect(address('https://example.com/dav/sans-extension'), isNull);
  });

  test('a guide read once still opens offline, a missing one is not an error',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final authorizations = <String?>[];
    server.listen((request) {
      authorizations.add(request.headers.value('authorization'));
      final found = request.uri.path == '/book.guide.json';
      request.response.statusCode = found ? 200 : 404;
      if (found) request.response.add(utf8.encode(_source));
      request.response.close();
    });
    final directory = await Directory.systemTemp.createTemp('guide');
    addTearDown(() => directory.delete(recursive: true));
    final service =
        BookGuideService(dio: Dio(), directory: () async => directory);
    final root = Uri.parse('http://127.0.0.1:${server.port}/');

    final guide = await service.load(root.resolve('book.guide.json'),
        headers: {'Authorization': 'Basic abc'});
    expect(guide?.recaps, hasLength(2));
    expect(authorizations, ['Basic abc']);
    expect(await service.load(root.resolve('other.guide.json')), isNull);

    await server.close(force: true);
    expect((await service.load(root.resolve('book.guide.json')))?.recaps,
        hasLength(2));
    await expectLater(
        service.load(root.resolve('other.guide.json')), throwsA(anything));
  });
}

const _source = '''
{"version": 1,
 "story": [{"fromMs": 5000, "text": "Tout."}],
 "recaps": [{"fromMs": 5000, "chapter": 2, "text": "Deux."},
            {"fromMs": 1000, "chapter": 1, "text": "Un."}],
 "characters": [{"id": "anna", "avatar": "AAAA", "states": [
   {"fromMs": 4000, "name": "Anna", "text": "Elle."},
   {"fromMs": 500, "name": "La voix", "text": "Qui ?"}]}]}
''';
