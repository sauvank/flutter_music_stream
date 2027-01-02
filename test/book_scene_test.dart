import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/models/book_guide.dart';
import 'package:music_reader_app/models/music_track.dart';
import 'package:music_reader_app/providers/book_guide_provider.dart';
import 'package:music_reader_app/services/book_guide_service.dart';

void main() {
  test('no scene is known before its moment', () {
    final guide = BookGuide.parse(jsonEncode({
      'version': 1,
      'scenes': [
        {'fromMs': 9000, 'image': 'b.jpg'},
        {'fromMs': 1000, 'image': 'a.jpg'},
      ],
    }));
    List<String> at(int ms) =>
        [for (final scene in guide.at(ms).scenes) scene.image];
    expect(at(999), isEmpty);
    expect(at(8999), ['a.jpg']);
    expect(at(9000), ['b.jpg', 'a.jpg']);
    expect(guide.revisionAt(8999), isNot(guide.revisionAt(9000)));
  });

  test('a guide can only name pictures of its own folder', () {
    final guide =
        Uri.parse('https://example.com/dav/Livre%20%5B1%5D.guide.json');
    Uri? address(String image) => BookGuideService.sceneAddress(guide, image);
    expect('${address('01a.jpg')}',
        'https://example.com/dav/Livre%20%5B1%5D.scenes/01a.jpg');
    for (final image in ['../x.jpg', 'https://evil.test/x.jpg', 'a.m4b', '']) {
      expect(address(image), isNull, reason: image);
    }
  });

  test('a scene is fetched once, kept offline, and retried after a failure',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <String>[];
    var status = 500;
    server.listen((request) {
      requests.add('${request.uri.path} '
          '${request.headers.value('authorization')}');
      request.response.statusCode = status;
      request.response.add([1, 2, 3]);
      request.response.close();
    });
    final directory = await Directory.systemTemp.createTemp('scenes');
    addTearDown(() => directory.delete(recursive: true));
    BookGuideProvider provider() => BookGuideProvider(
          headersFor: (_) => {'Authorization': 'Basic abc'},
          service:
              BookGuideService(dio: Dio(), directory: () async => directory),
        );
    final track = MusicTrack(
      id: 'x',
      title: 'x',
      uri: 'http://127.0.0.1:${server.port}/book.m4b',
      addedAt: DateTime.utc(2026),
    );
    final bytes = Uint8List.fromList([1, 2, 3]);

    final first = provider();
    await expectLater(first.scene(track, 'a.jpg'), throwsA(anything));
    status = 200;
    expect(await first.scene(track, 'a.jpg'), bytes);
    expect(await first.scene(track, 'a.jpg'), bytes);
    expect(requests, List.filled(2, '/book.scenes/a.jpg Basic abc'));

    await server.close(force: true);
    expect(await provider().scene(track, 'a.jpg'), bytes);
  });

  test('a copy finds its guide by fingerprint, whatever its first address',
      () async {
    final id = 'ab' * 32;
    final guide = jsonEncode({'version': 1, 'text': 'text.json'});
    final answers = {
      '/dav/Music/guides.json': jsonEncode({
        'guides': {
          id: 'Books/My Book [1].guide.json',
          'cd' * 32: '../../private.guide.json',
        },
      }),
      '/dav/Music/Books/My%20Book%20%5B1%5D.guide.json': guide,
      '/dav/Music/Books/My%20Book%20%5B1%5D.scenes/a.jpg': 'picture',
    };
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <String>[];
    server.listen((request) {
      requests.add(request.uri.path);
      final answer = answers[request.uri.path];
      request.response.statusCode = answer == null ? 404 : 200;
      if (answer != null) request.response.add(utf8.encode(answer));
      request.response.close();
    });
    final directory = await Directory.systemTemp.createTemp('fingerprint');
    addTearDown(() => directory.delete(recursive: true));
    final root = Uri.parse('http://127.0.0.1:${server.port}/dav/Music/');
    // A server that is gone must not hide the one that has the guide.
    final gone = Uri.parse('http://127.0.0.1:1/');
    BookGuideProvider provider() => BookGuideProvider(
          headersFor: (_) => const {},
          servers: () => [gone, root],
          service:
              BookGuideService(dio: Dio(), directory: () async => directory),
        );
    MusicTrack copy(String id) => MusicTrack(
          id: id,
          title: 'x',
          uri: 'file:///music/x.m4b',
          sourceUri: gone.resolve('old/x.m4b').toString(),
          addedAt: DateTime.utc(2026),
        );
    Future<void> found(BookGuideProvider provider) async {
      final done = Completer<void>();
      provider.addListener(done.complete);
      expect(provider.guideOf(copy(id)), isNull);
      await done.future.timeout(const Duration(seconds: 10));
      expect(provider.guideOf(copy(id))?.text, 'text.json');
    }

    final online = provider();
    await found(online);
    expect(utf8.decode(await online.scene(copy(id), 'a.jpg')), 'picture');
    // The list cannot send the app outside the server folder.
    expect(
        await BookGuideService(dio: Dio(), directory: () async => directory)
            .index(root),
        hasLength(1));
    expect(requests.every(answers.containsKey), isTrue);

    await server.close(force: true);
    await found(provider());
  });
}
