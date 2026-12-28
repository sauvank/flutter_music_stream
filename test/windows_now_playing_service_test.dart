import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/services/windows_now_playing_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.ryanheise.just_audio.methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> update({String? artworkUri, bool enabled = true}) =>
      WindowsNowPlayingService(enabled: enabled).update(
        title: 'Été',
        artist: 'Artiste',
        album: 'Album',
        artworkUri: artworkUri,
      );

  test('sends the track and the path of its artwork', () async {
    final artwork = Uri.file('/art/a b.jpg');
    await update(artworkUri: artwork.toString());

    expect(calls.single.method, 'setNowPlaying');
    expect(calls.single.arguments, {
      'title': 'Été',
      'artist': 'Artiste',
      'album': 'Album',
      'artworkPath': artwork.toFilePath(),
    });
  });

  test('leaves out artwork that is not a local file', () async {
    await update(artworkUri: 'https://example.com/a.jpg');
    expect((calls.single.arguments as Map)['artworkPath'], isNull);
  });

  test('stays silent on other platforms', () async {
    await update(enabled: false);
    expect(calls, isEmpty);
  });
}
