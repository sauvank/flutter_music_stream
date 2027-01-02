import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/l10n/l10n.dart';
import 'package:music_reader_app/models/music_playlist.dart';
import 'package:music_reader_app/models/music_track.dart';
import 'package:music_reader_app/providers/book_guide_provider.dart';
import 'package:music_reader_app/providers/bookmark_provider.dart';
import 'package:music_reader_app/providers/download_queue_provider.dart';
import 'package:music_reader_app/providers/library_provider.dart';
import 'package:music_reader_app/providers/player_provider.dart';
import 'package:music_reader_app/providers/server_library.dart';
import 'package:music_reader_app/providers/server_provider.dart';
import 'package:music_reader_app/screens/desktop/desktop_navigation.dart';
import 'package:music_reader_app/screens/desktop/desktop_shell.dart';
import 'package:music_reader_app/models/book_guide.dart';
import 'package:music_reader_app/services/library_service.dart';
import 'package:music_reader_app/services/playlist_service.dart';
import 'package:music_reader_app/services/remote_server_service.dart';
import 'package:music_reader_app/services/server_profile_service.dart';
import 'package:provider/provider.dart';

import 'fake_audio_player.dart';

/// The desktop window over an in-memory library and a silent player.
class DesktopHarness {
  DesktopHarness._(this.library, this.audio, this.player, this._guide);

  static Future<DesktopHarness> create({
    required List<MusicTrack> tracks,
    List<MusicPlaylist> playlists = const [],
    BookGuide? guide,
  }) async {
    final library = LibraryProvider(_Tracks(tracks), _Playlists(playlists));
    await library.load();
    final audio = FakeAudioPlayer();
    return DesktopHarness._(
      library,
      audio,
      PlayerProvider(audioPlayer: audio, fadeDuration: Duration.zero),
      _Guide(guide),
    );
  }

  final LibraryProvider library;
  final FakeAudioPlayer audio;
  final PlayerProvider player;
  final _Guide _guide;
  final navigator = DesktopNavigator();
  late final _downloads = _NoDownloads(library);
  late final _servers =
      ServerProvider(ServerProfileService(), RemoteServerService());

  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    Brightness brightness = Brightness.dark,
    double textScale = 1,
    String? fontFamily,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<LibraryProvider>.value(value: library),
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider<BookGuideProvider>.value(value: _guide),
        ChangeNotifierProvider(create: (_) => BookmarkProvider()),
        ChangeNotifierProvider<DownloadQueueProvider>.value(value: _downloads),
        ChangeNotifierProvider<ServerProvider>.value(value: _servers),
        ChangeNotifierProvider(create: (_) => ServerLibrary(library, _servers)),
      ],
      child: SpaceToPlay(
          child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData(
          fontFamily: fontFamily,
          platform: TargetPlatform.windows,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF7C4DFF),
            brightness: brightness,
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: DesktopShell(navigator: navigator),
      )),
    ));
    await tester.pumpAndSettle();
    await settle(tester);
  }
}

/// Also lets the player's delayed track announcement run.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 500));
}

class _Guide extends BookGuideProvider {
  _Guide(this._guide) : super(headersFor: (_) => const {});
  final BookGuide? _guide;

  @override
  BookGuide? guideOf(MusicTrack? track) =>
      track?.isAudiobook ?? false ? _guide : null;
}

class _Tracks extends LibraryService {
  _Tracks(this._tracks);
  final List<MusicTrack> _tracks;

  @override
  Future<List<MusicTrack>> load() async => _tracks;

  @override
  Future<void> save(List<MusicTrack> tracks) async {}
}

class _Playlists extends PlaylistService {
  _Playlists(this._playlists);
  final List<MusicPlaylist> _playlists;

  @override
  Future<List<MusicPlaylist>> load() async => _playlists;

  @override
  Future<void> save(List<MusicPlaylist> playlists) async {}
}

class _NoDownloads extends DownloadQueueProvider {
  _NoDownloads(super.library);

  @override
  List<TaskRecord> get records => const [];
}
