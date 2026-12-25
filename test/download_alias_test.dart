import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/models/music_track.dart';
import 'package:music_reader_app/providers/library_provider.dart';
import 'package:music_reader_app/services/library_service.dart';
import 'package:music_reader_app/services/playlist_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a server copy of a known file counts as downloaded after a restart',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    const url = 'https://192.168.1.100/music/song.flac';
    final library = LibraryProvider(_Service(), PlaylistService());
    await library.load();

    final added = await library.importDownloadedFile(
      sourcePath: '/media/music/song.flac',
      originalName: 'song.flac',
      sourceUri: url,
    );
    expect(added, isFalse);
    expect(library.trackCount, 1);
    expect(library.downloadedSourceUris, contains(url));

    final restarted = LibraryProvider(_Service(), PlaylistService());
    await restarted.load();
    expect(restarted.downloadedSourceUris, contains(url));
    expect(restarted.trackForSourceUri(url)?.id, 'same');
  });
}

MusicTrack _track({String? sourceUri}) => MusicTrack(
      id: 'same',
      title: 'Song',
      uri: 'file:///media/music/song.flac',
      addedAt: DateTime.utc(2026),
      metadataRead: true,
      sourceUri: sourceUri,
      source: sourceUri == null
          ? MusicSource.localImport
          : MusicSource.serverDownload,
    );

class _Service extends LibraryService {
  @override
  Future<List<MusicTrack>> load() async => [_track()];

  @override
  Future<MusicTrack> importDownloadedFile({
    required String sourcePath,
    required String originalName,
    String? sourceUri,
  }) async =>
      _track(sourceUri: sourceUri);
}
