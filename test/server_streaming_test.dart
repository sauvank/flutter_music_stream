import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_reader_app/models/music_playlist.dart';
import 'package:music_reader_app/models/music_track.dart';
import 'package:music_reader_app/models/remote_audio_entry.dart';
import 'package:music_reader_app/models/server_profile.dart';
import 'package:music_reader_app/providers/library_provider.dart';
import 'package:music_reader_app/providers/player_provider.dart';
import 'package:music_reader_app/providers/server_library.dart';
import 'package:music_reader_app/providers/server_provider.dart';
import 'package:music_reader_app/services/library_service.dart';
import 'package:music_reader_app/services/playlist_service.dart';
import 'package:music_reader_app/services/remote_server_service.dart';
import 'package:music_reader_app/services/server_matcher.dart';
import 'package:music_reader_app/services/server_profile_service.dart';
import 'package:music_reader_app/services/stream_relay.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_audio_player.dart';

final _root = Uri.parse('https://music.example/dav/');

RemoteAudioEntry _file(String path) => RemoteAudioEntry(
      name: path.split('/').last,
      uri: _root.resolveUri(Uri(pathSegments: path.split('/'))),
      isDirectory: false,
    );

MusicTrack _track(
  String id,
  String title, {
  String artist = 'Lune',
  String album = 'Aurore',
  int? number,
  int order = 0,
  String extension = 'flac',
  MusicSource source = MusicSource.localImport,
}) =>
    MusicTrack(
      id: id,
      title: title,
      artist: artist,
      album: album,
      trackNumber: number,
      uri: 'file:///music/$id.$extension',
      addedAt: DateTime.utc(2026).add(Duration(seconds: order)),
      source: source,
      metadataRead: true,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('matching', () {
    test('tells the same title apart by album', () {
      final files = [
        _file('Lune - Aurore (2015)/01 - Intro.flac'),
        _file('Lune - Zénith (2018)/01 - Intro.flac'),
      ];
      final links = matchServerFiles([
        _track('z', 'Intro', album: 'Zénith', number: 1),
        _track('a', 'Intro', number: 1),
      ], files);
      expect(links['a']?.uri, files[0].uri);
      expect(links['z']?.uri, files[1].uri);
    });

    test('leaves a doubtful track alone', () {
      final links = matchServerFiles(
        [_track('x', 'Intro', artist: 'Autre', album: 'Ailleurs')],
        [_file('Lune - Aurore/01 - Intro.flac')],
      );
      expect(links, isEmpty);
    });

    test('places a renamed file by its rank in the import', () {
      final files = [
        for (var i = 1; i <= 9; i++)
          _file('Lune - Aurore/${i == 5 ? 'sans titre' : 'Titre numéro $i'}'
              '.flac'),
      ]..sort((a, b) => a.uri.path.compareTo(b.uri.path));
      // Lower case sorts after capitals, so it was imported last.
      final links = matchServerFiles([
        _track('odd', '唱', order: 8),
        for (final (order, i) in [1, 2, 3, 4, 6, 7, 8, 9].indexed)
          _track('t$i', 'Titre numéro $i', order: order),
      ], files);
      expect(links['odd']?.name, 'sans titre.flac');
      expect(links['t6']?.name, 'Titre numéro 6.flac');
    });

    test('reads what a path tells', () {
      final track = trackFromServerFile(
          _file('Albums/Lune - Aurore (2015)/CD2/04 - Brume.flac'),
          DateTime.utc(2026));
      expect(track.title, 'Brume');
      expect(track.artist, 'Lune');
      expect(track.album, 'Aurore');
      expect((track.discNumber, track.trackNumber), (2, 4));
      expect(track.isStream, isTrue);
    });
  });

  group('library', () {
    late _Files service;
    late LibraryProvider library;
    final brume = _file('Lune - Aurore/01 - Brume.flac');
    final echo = _file('Lune - Aurore/02 - Écho.flac');

    setUp(() async {
      service = _Files([
        _track('b', 'Brume', number: 1).copyWith(favorite: true, playCount: 3),
      ]);
      library = LibraryProvider(service, _Playlists())
        ..streamsFromServers = true;
      await library.load();
    });

    test('a lost copy streams and keeps its history', () async {
      service.missing = {'b'};
      await library.adoptServerFiles(_root, [brume, echo]);
      final track = library.trackById('b')!;
      expect(track.isStream, isTrue);
      expect(track.uri, brume.uri.toString());
      expect((track.favorite, track.playCount), (true, 3));
      expect(library.allTracks.map((track) => track.title),
          unorderedEquals(['Brume', 'Écho']));
      expect(library.downloadedSourceUris, isEmpty);
    });

    test('a copy still there is kept and not listed twice', () async {
      await library.adoptServerFiles(_root, [brume]);
      final track = library.allTracks.single;
      expect(track.isStream, isFalse);
      expect(track.isReleasable, isTrue);
    });

    test('streams follow the server, except when it answers nothing', () async {
      await library.adoptServerFiles(_root, [brume, echo]);
      await library.adoptServerFiles(_root, []);
      expect(library.trackCount, 2);
      await library.adoptServerFiles(_root, [brume]);
      expect(library.allTracks.single.title, 'Brume');
    });

    test('a drive gone from the server does not empty the library', () async {
      final drive = [for (var i = 0; i < 30; i++) _file('Disque/Titre $i.mp3')];
      await library.adoptServerFiles(_root, [brume, ...drive]);
      await library.adoptServerFiles(_root, [brume]);
      expect(library.trackCount, 31);
    });

    test('a removed server takes its streams away, not the copies', () async {
      await library.adoptServerFiles(_root, [brume, echo]);
      final id = 'remote:${echo.uri}';
      final playlist = (await library.createPlaylist('Route'))!;
      await library.addTracksToPlaylist(playlist.id, ['b', id]);
      List<String> titles(Iterable<MusicTrack> tracks) =>
          [for (final track in tracks) track.title];
      library.setStreamRoots([_root]);
      expect(library.trackCount, 2);

      library.setStreamRoots([Uri.parse('https://other.example/dav/')]);
      expect(titles(library.allTracks), ['Brume']);
      expect(titles(library.tracks), ['Brume']);
      expect(titles(library.tracksForPlaylist(library.playlists.single)),
          ['Brume']);
      expect(library.tracksByIds([id]), isEmpty);
      // Other devices must not take it for a deletion.
      expect(library.storedTracks, hasLength(2));

      library.setStreamRoots([_root]);
      expect(library.trackCount, 2);
      expect(library.tracksForPlaylist(library.playlists.single), hasLength(2));
    });

    test('the library follows the list of servers', () async {
      await library.adoptServerFiles(Uri.parse('https://music.example/dav/'), [
        RemoteAudioEntry(
          name: '02 - Écho.flac',
          uri: Uri.parse('https://music.example/dav/02%20-%20Echo.flac'),
          isDirectory: false,
        ),
      ]);
      final servers = ServerProvider(_Profiles(), RemoteServerService());
      final link = ServerLibrary(library, servers)..start();
      expect(library.trackCount, 1);
      await servers.load();
      expect(library.trackCount, 2);
      servers.profiles.clear();
      servers.notifyListeners();
      expect(library.trackCount, 1);
      link.dispose();
    });

    test('a download fills the streamed track, removing it streams again',
        () async {
      await library.adoptServerFiles(_root, [brume, echo]);
      final id = 'remote:${echo.uri}';
      final playlist = (await library.createPlaylist('Route'))!;
      await library.addTracksToPlaylist(playlist.id, [id]);

      await library.importDownloadedFile(
        sourcePath: 'part',
        originalName: echo.name,
        sourceUri: echo.uri.toString(),
      );
      expect(library.trackCount, 2);
      expect(library.trackById(id)!.uri, startsWith('file:'));
      expect(library.downloadedSourceUris, contains(echo.uri.toString()));

      // Deleting on a computer only gives up the copy.
      await library.deleteTracks([id]);
      expect(service.deletedAudio, [id]);
      expect(library.trackById(id)!.isStream, isTrue);
      expect(library.playlists.single.trackIds, [id]);
    });
  });

  test('credentials only go to the folder of their server', () async {
    final servers = ServerProvider(_Profiles(), RemoteServerService());
    await servers.load();
    await servers.loadCredentials();
    Map<String, String> headers(String uri) =>
        servers.headersFor(Uri.parse(uri));
    expect(headers('https://music.example/dav/a.flac'), isNotEmpty);
    for (final other in [
      'https://music.example/private/a.flac',
      'https://music.example/davos/a.flac',
      'http://music.example/dav/a.flac',
      'https://music.example:8443/dav/a.flac',
      'https://music.example.evil.test/dav/a.flac',
    ]) {
      expect(headers(other), isEmpty, reason: other);
    }
  });

  group('player', () {
    test('repeats a play call that Windows lost', () async {
      final audio = _LosesFirstPlay();
      final player = PlayerProvider(
        audioPlayer: audio,
        fadeDuration: Duration.zero,
        insistsOnPlaying: true,
      );
      final track = _track('b', 'Brume');
      await player.playTrack(track, [track]);
      expect(audio.isPlaying, isFalse);
      expect(player.loading, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(audio.isPlaying, isTrue);
      expect(player.loading, isFalse);
      player.dispose();
    });

    test('a refused track is reported instead of playing another', () async {
      final audio = FakeAudioPlayer();
      final relay = StreamRelay((_) => const {});
      final player = PlayerProvider(
        audioPlayer: audio,
        fadeDuration: Duration.zero,
        insistsOnPlaying: true,
        isAvailable: (_) async => true,
        relay: relay,
      );
      final queue = [
        for (final name in ['Un', 'Deux'])
          trackFromServerFile(_file('a/$name.flac'), DateTime.utc(2026)),
      ];
      await player.playTrack(queue[1], queue);
      relay.fetcher.onRefused!(Uri.parse(queue[1].uri));
      await Future<void>.delayed(Duration.zero);
      expect(player.unavailable.value?.title, 'Deux');
      expect(player.current?.title, 'Deux');
      expect(player.playing, isFalse);
      player.dispose();
    });

    for (final insists in [true, false]) {
      test('a restored book shows that it loads, insisting: $insists',
          () async {
        final audio = _AnswersLate();
        final player = PlayerProvider(
          audioPlayer: audio,
          fadeDuration: Duration.zero,
          insistsOnPlaying: insists,
          isAvailable: (_) async => true,
        );
        final track = _track('b', 'Brume');
        await player.restoreQueue([track], track.id);
        expect(player.loading, isFalse);

        // The server has yet to answer: the button already says so.
        final tap = player.toggle();
        await pumpEventQueue();
        expect(audio.isPlaying, isFalse);
        expect(player.loading, isTrue);
        expect(player.playing, isTrue);

        audio.answer.complete();
        await tap;
        if (insists) {
          audio.currentPosition += const Duration(seconds: 1);
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        expect(audio.isPlaying, isTrue);
        expect(player.loading, isFalse);
        player.dispose();
      });
    }

    test('a second tap gives up waiting for the server', () async {
      final audio = _AnswersLate();
      final player = PlayerProvider(
        audioPlayer: audio,
        fadeDuration: Duration.zero,
        isAvailable: (_) async => true,
      );
      final track = _track('b', 'Brume');
      await player.restoreQueue([track], track.id);
      final tap = player.toggle();
      await pumpEventQueue();
      await player.toggle();
      expect(player.loading, isFalse);
      audio.answer.complete();
      await tap;
      expect(audio.isPlaying, isFalse);
      expect(player.playing, isFalse);
      player.dispose();
    });

    test('a chosen track stops loading once the player has it', () async {
      final audio = FakeAudioPlayer();
      final player = PlayerProvider(
        audioPlayer: audio,
        fadeDuration: Duration.zero,
        isAvailable: (_) async => true,
      );
      final track = _track('b', 'Brume');
      await player.playTrack(track, [track]);
      expect(audio.isPlaying, isTrue);
      expect(player.loading, isFalse);
      player.dispose();
    });

    test('a book slow to open keeps its bookmark', () async {
      const bookmark = Duration(hours: 2, minutes: 31);
      final audio = _OpensSlowly();
      final saved = <Duration>[];
      final player = PlayerProvider(
        audioPlayer: audio,
        fadeDuration: Duration.zero,
        onPositionChanged: (_, position) async => saved.add(position),
      );
      final book = MusicTrack(
        id: 'b',
        title: 'Dune',
        artist: 'Lune',
        album: 'Dune',
        genre: 'Audiobook',
        uri: 'file:///music/b.m4b',
        durationMs: const Duration(hours: 18).inMilliseconds,
        lastPositionMs: bookmark.inMilliseconds,
        addedAt: DateTime.utc(2026),
      );
      expect(book.isAudiobook, isTrue);
      await player.playTrack(book, [book]);

      // Windows says 0:00 until the file is open, whatever is pressed.
      audio.state = ProcessingState.loading;
      audio.emitPosition(Duration.zero);
      await pumpEventQueue();
      await audio.pause();
      await pumpEventQueue();
      expect(saved, isEmpty);

      // Open, but at its start: brought back to the bookmark.
      await audio.play();
      audio.state = ProcessingState.ready;
      audio.emitPosition(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(saved, isEmpty);
      expect(audio.currentPosition, bookmark);

      audio.emitPosition(bookmark + const Duration(seconds: 1));
      await pumpEventQueue();
      expect(saved, [bookmark + const Duration(seconds: 1)]);

      // From there, going back is the listener's choice.
      await player.seek(const Duration(minutes: 5));
      expect(saved.last, const Duration(minutes: 5));
      player.dispose();
    });

    test('pausing while it starts is not overruled', () async {
      final audio = _LosesFirstPlay();
      final player = PlayerProvider(
        audioPlayer: audio,
        fadeDuration: Duration.zero,
        insistsOnPlaying: true,
      );
      final track = _track('b', 'Brume');
      await player.playTrack(track, [track]);
      await player.toggle();
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(audio.isPlaying, isFalse);
      expect(player.playing, isFalse);
      player.dispose();
    });

    test('a missing file is reported and streams get their access', () async {
      final audio = FakeAudioPlayer();
      final player = PlayerProvider(
        audioPlayer: audio,
        fadeDuration: Duration.zero,
        isAvailable: (track) async => track.isStream,
        headersFor: (uri) => {'Authorization': 'for ${uri.host}'},
      );
      final lost = _track('b', 'Brume');
      await player.playTrack(lost, [lost]);
      expect(player.unavailable.value?.id, 'b');
      expect(audio.isPlaying, isFalse);

      final stream =
          trackFromServerFile(_file('a/Brume.flac'), DateTime.utc(2026));
      await player.playTrack(stream, [stream]);
      expect(player.unavailable.value, isNull);
      expect((audio.sources.single as UriAudioSource).headers,
          {'Authorization': 'for music.example'});
      player.dispose();
    });
  });
}

/// Holds every seek until the server has answered.
class _AnswersLate extends FakeAudioPlayer {
  final answer = Completer<void>();

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    await answer.future;
    await super.seek(position, index: index);
  }
}

class _OpensSlowly extends FakeAudioPlayer {
  ProcessingState state = ProcessingState.loading;

  @override
  ProcessingState get processingState => state;
}

class _LosesFirstPlay extends FakeAudioPlayer {
  int _calls = 0;

  @override
  Future<void> play() async {
    if (++_calls == 1) return;
    await super.play();
    currentPosition += const Duration(milliseconds: 40);
  }
}

class _Files extends LibraryService {
  _Files(this._tracks);
  final List<MusicTrack> _tracks;
  Set<String> missing = {};
  final deletedAudio = <String>[];

  @override
  Future<List<MusicTrack>> load() async => _tracks;

  @override
  Future<void> save(List<MusicTrack> tracks) async {}

  @override
  Future<Set<String>> missingFiles(Iterable<MusicTrack> tracks) async =>
      missing;

  @override
  Future<void> deletePrivateExtras(MusicTrack track) async {}

  @override
  Future<void> deleteAudio(MusicTrack track) async =>
      deletedAudio.add(track.id);

  @override
  Future<MusicTrack> importDownloadedFile({
    required String sourcePath,
    required String originalName,
    String? sourceUri,
  }) async =>
      _track('copy', originalName, source: MusicSource.serverDownload)
          .copyWith(sourceUri: sourceUri);
}

class _Playlists extends PlaylistService {
  @override
  Future<List<MusicPlaylist>> load() async => [];

  @override
  Future<void> save(List<MusicPlaylist> playlists) async {}
}

class _Profiles extends ServerProfileService {
  @override
  Future<List<ServerProfile>> load() async => const [
        ServerProfile(
          id: 's',
          name: 'Musique',
          baseUrl: 'https://music.example/dav',
          type: ServerType.webdav,
          username: 'user',
        ),
      ];

  @override
  Future<String> readPassword(String profileId) async => 'example';
}
