import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models/server_profile.dart';
import 'providers/appearance_provider.dart';
import 'providers/book_guide_provider.dart';
import 'providers/bookmark_provider.dart';
import 'services/sync/desktop_firebase_options.dart';
import 'providers/library_provider.dart';
import 'providers/download_queue_provider.dart';
import 'providers/player_provider.dart';
import 'providers/server_library.dart';
import 'providers/server_provider.dart';
import 'providers/sync_provider.dart';
import 'screens/desktop/desktop_shell.dart';
import 'screens/home_screen.dart';
import 'services/appearance_settings_service.dart';
import 'services/audio_access.dart';
import 'services/home_widget_service.dart';
import 'services/library_service.dart';
import 'services/lyrics_service.dart';
import 'services/playlist_service.dart';
import 'services/playback_settings_service.dart';
import 'services/remote_server_service.dart';
import 'services/stream_relay.dart';
import 'services/server_profile_service.dart';
import 'services/listening_log.dart';
import 'services/sync/browser_sign_in.dart';
import 'services/sync/sync_account.dart';
import 'services/sync/sync_remote.dart';
import 'services/sync/sync_service.dart';
import 'services/windows_now_playing_service.dart';
import 'l10n/l10n.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      const ['Bricolage Grotesque'],
      await rootBundle.loadString('assets/fonts/OFL.txt'),
    );
  });
  final appearanceSettings = AppearanceSettingsService();
  final appearance = AppearanceProvider(
    appearanceSettings,
    themeMode: await appearanceSettings.loadThemeMode(),
    locale: await appearanceSettings.loadLocale(),
  );
  // Native notifications are configured outside the widget tree.
  AppLocalizations localizations() => lookupAppLocalizations(
        appearance.locale ??
            basicLocaleListResolution(
              WidgetsBinding.instance.platformDispatcher.locales,
              AppLocalizations.supportedLocales,
            ),
      );
  // just_audio_background only exists on mobile and macOS; on Windows,
  // WindowsNowPlayingService describes the track to the system instead.
  if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.sauvank.musicstream.audio',
      androidNotificationChannelName: localizations().audioChannelName,
      androidNotificationOngoing: true,
      // A white glyph: the launcher icon would render as a blank square.
      androidNotificationIcon: 'drawable/ic_stat_musicstream',
    );
  }
  final library = LibraryProvider(LibraryService(), PlaylistService());
  final downloads = DownloadQueueProvider(library);
  final servers = ServerProvider(
    ServerProfileService(),
    RemoteServerService(),
  );
  final playbackSettings = PlaybackSettingsService();
  final fadeDuration = await playbackSettings.loadFadeDuration();
  final volume = await playbackSettings.loadVolume();
  final audiobookSpeed = await playbackSettings.loadAudiobookSpeed();
  final savedQueue = await playbackSettings.loadQueue();
  final bookmarks = BookmarkProvider();
  final listeningLog = await ListeningLog.open();
  await library.load();
  await bookmarks.load().catchError((Object error) {
    debugPrint('Bookmarks unreadable: ${error.runtimeType}');
  });
  // The native downloader takes up to a second to start; keep it off the
  // first frame. Orphan cleanup runs first so resumed downloads cannot race
  // with it.
  unawaited(library
      .removeOrphanFiles()
      .then((_) => downloads.initialize(localizations()))
      .then((_) async {
    // Picks up files added to the phone since the last launch.
    if (library.deviceMediaEnabled && await AudioAccess.granted()) {
      await library.scanDeviceMedia();
    }
  }).catchError((Object error) {
    debugPrint('Startup background work failed: $error');
  }));
  appearance.addListener(
    () => downloads.configureNotifications(localizations()),
  );
  await servers.load();
  // Computers stream; phones keep the copies that work offline.
  final computer = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  library.streamsFromServers = computer;
  final serverLibrary = ServerLibrary(library, servers);
  StreamRelay? relay;
  if (Platform.isWindows) {
    relay = StreamRelay(servers.headersFor);
    try {
      await relay.start();
    } catch (error) {
      debugPrint('Stream relay unavailable: ${error.runtimeType}');
      relay = null;
    }
  }
  if (computer) {
    try {
      await servers.loadCredentials();
    } catch (error) {
      debugPrint('Server credentials unreadable: ${error.runtimeType}');
    }
  }
  final firebaseReady = await _initializeFirebase();
  final sync = SyncProvider(
    SyncService(),
    firebaseReady ? FirestoreSyncRemote() : const _NoSyncRemote(),
    firebaseReady
        ? FirebaseSyncAccount(browser: _browserSignIn())
        : const UnavailableSyncAccount(),
    library,
    servers: servers,
    bookmarks: bookmarks,
  );
  await sync.load();
  sync.startAutoSync();
  if (computer) serverLibrary.start();
  runApp(MusicStreamApp(
    library: library,
    downloads: downloads,
    servers: servers,
    serverLibrary: serverLibrary,
    relay: relay,
    sync: sync,
    bookmarks: bookmarks,
    listeningLog: listeningLog,
    appearance: appearance,
    localizations: localizations,
    playbackSettings: playbackSettings,
    fadeDuration: fadeDuration,
    volume: volume,
    audiobookSpeed: audiobookSpeed,
    savedQueue: savedQueue,
  ));
}

class MusicStreamApp extends StatelessWidget {
  const MusicStreamApp({
    super.key,
    required this.library,
    required this.downloads,
    required this.servers,
    required this.serverLibrary,
    this.relay,
    required this.sync,
    required this.bookmarks,
    required this.listeningLog,
    required this.appearance,
    required this.localizations,
    required this.playbackSettings,
    required this.fadeDuration,
    required this.volume,
    required this.audiobookSpeed,
    this.savedQueue,
  });
  final LibraryProvider library;
  final DownloadQueueProvider downloads;
  final ServerProvider servers;
  final ServerLibrary serverLibrary;
  final StreamRelay? relay;
  final SyncProvider sync;
  final BookmarkProvider bookmarks;
  final ListeningLog listeningLog;
  final AppearanceProvider appearance;
  final AppLocalizations Function() localizations;
  final PlaybackSettingsService playbackSettings;
  final Duration fadeDuration;
  final double volume;
  final double audiobookSpeed;
  final ({List<String> trackIds, String? currentId})? savedQueue;

  /// Reloads the last session paused, with the tracks still in the library.
  PlayerProvider _restoreQueue(PlayerProvider player) {
    final saved = savedQueue;
    if (saved != null) {
      unawaited(player
          .restoreQueue(library.tracksByIds(saved.trackIds), saved.currentId)
          .catchError((Object error) {
        debugPrint('Queue restore failed: $error');
      }));
    }
    if (library.streamsFromServers) {
      // Tracks found on the server after launch play from there.
      library.addListener(() => player.relocateRestored(library.trackById));
      // A removed server takes its tracks out of the queue too.
      library.addListener(() => unawaited(player.removeTracksByIds({
            for (final track in player.queue)
              if (track.isStream && !library.isShown(track)) track.id,
          })));
    }
    return player;
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: downloads),
          ChangeNotifierProvider.value(value: servers),
          ChangeNotifierProvider.value(value: serverLibrary),
          ChangeNotifierProvider.value(value: sync),
          ChangeNotifierProvider.value(value: bookmarks),
          ChangeNotifierProvider.value(value: appearance),
          ChangeNotifierProvider(
            create: (_) => BookGuideProvider(
              headersFor: servers.headersFor,
              prepare: servers.loadCredentials,
              servers: () => [
                for (final profile in servers.profiles)
                  if (profile.type != ServerType.ftp) servers.rootOf(profile),
              ],
            ),
          ),
          ChangeNotifierProvider(
            create: (_) => _restoreQueue(PlayerProvider(
              headersFor: servers.headersFor,
              relay: relay,
              log: listeningLog,
              isAvailable: !library.streamsFromServers
                  ? null
                  : (track) async {
                      final uri = Uri.parse(track.uri);
                      return !uri.isScheme('file') ||
                          await File.fromUri(uri).exists();
                    },
              insistsOnPlaying: Platform.isWindows,
              onPositionChanged: library.savePosition,
              onTrackListened: library.recordPlayed,
              onCurrentTrackChanged: (track) async {
                try {
                  final lyrics = LyricsService.shared;
                  if (await lyrics.automaticSearchPreference() != true) return;
                  if (await lyrics.load(track.id) != null) return;
                  await lyrics.searchOnline(track);
                } catch (_) {
                  // Automatic enrichment must never interrupt playback.
                }
              },
              displayMetadata: (value) => localizations().metadata(value),
              onNowPlayingChanged: (track, playing) {
                if (!playing && track?.isAudiobook == true) {
                  unawaited(
                      sync.autoSync(delay: const Duration(milliseconds: 500)));
                }
                final l10n = localizations();
                const HomeWidgetService().update(
                  title: track?.title,
                  artist: track == null ? null : l10n.metadata(track.artist),
                  artworkUri: track?.artworkUri,
                  playing: playing,
                  idleTitle: l10n.widgetIdle,
                );
                const WindowsNowPlayingService().update(
                  title: track == null ? null : l10n.metadata(track.title),
                  artist: track == null ? null : l10n.metadata(track.artist),
                  album: track == null ? null : l10n.metadata(track.album),
                  artworkUri: track?.artworkUri,
                );
              },
              fadeDuration: fadeDuration,
              volume: volume,
              audiobookSpeed: audiobookSpeed,
              onAudiobookSpeedChanged: playbackSettings.saveAudiobookSpeed,
              onFadeDurationChanged: playbackSettings.saveFadeDuration,
              onVolumeChanged: playbackSettings.saveVolume,
              onQueueChanged: (ids, currentId) =>
                  unawaited(playbackSettings.saveQueue(ids, currentId)),
            )),
          ),
        ],
        child: Builder(
          builder: (context) => SpaceToPlay(
              enabled:
                  Platform.isWindows || Platform.isLinux || Platform.isMacOS,
              child: MaterialApp(
                title: 'MusicStream',
                debugShowCheckedModeBanner: false,
                themeMode: context.select<AppearanceProvider, ThemeMode>(
                  (appearance) => appearance.themeMode,
                ),
                locale: context.select<AppearanceProvider, Locale?>(
                  (appearance) => appearance.locale,
                ),
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                theme: _theme(Brightness.light),
                darkTheme: _theme(Brightness.dark),
                home: const HomeScreen(),
              )),
        ),
      );

  ThemeData _theme(Brightness brightness) {
    final colors = ColorScheme.fromSeed(
      seedColor: const Color(0xFF7C4DFF),
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: colors,
      useMaterial3: true,
      scaffoldBackgroundColor: brightness == Brightness.dark
          ? const Color(0xFF0D0C12)
          : const Color(0xFFF8F6FC),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colors.surfaceContainerHighest.withValues(alpha: .55),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }
}

/// Builds without the local Firebase config still run, without account
/// sync. Native config comes from google-services.json / the plist.
Future<bool> _initializeFirebase() async {
  try {
    if (Platform.isWindows || Platform.isLinux) {
      final options = desktopFirebaseOptions();
      if (options == null) return false;
      await Firebase.initializeApp(options: options);
    } else {
      await Firebase.initializeApp();
    }
    return true;
  } catch (error) {
    debugPrint('Firebase unavailable, sync disabled: $error');
    return false;
  }
}

class _NoSyncRemote implements SyncRemote {
  const _NoSyncRemote();

  @override
  Future<RemoteSyncFile?> download(String uid) =>
      Future.error(StateError('Sync unavailable'));

  @override
  Future<void> upload(
    String uid,
    Map<String, Object?> envelope, {
    required RemoteSyncFile? replacing,
  }) =>
      Future.error(StateError('Sync unavailable'));
}

/// Google sign-in for computers, through a page of the sync project's site.
BrowserSignIn Function()? _browserSignIn() {
  final domain = desktopFirebaseOptions()?.authDomain;
  if (!(Platform.isWindows || Platform.isLinux) || domain == null) return null;
  return () => BrowserSignIn(
        page: Uri.https(domain, '/pc/login'),
        open: (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
      );
}
