import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get downloadEntireServer => 'Download entire server';

  @override
  String get downloadAll => 'Download all';

  @override
  String downloadPreparing(String name) {
    return 'Preparing “$name”… You can keep browsing.';
  }

  @override
  String get downloadPreparingShort => 'Preparing downloads…';

  @override
  String get downloadPreparationHint =>
      'Scanning continues while you browse. Files already on your device will be skipped.';

  @override
  String get downloadFtpHint =>
      'You can browse MusicStream. Keep the app open during FTP transfers.';

  @override
  String downloadWaitingSummary(int waiting, int paused) {
    return '$waiting queued · $paused paused';
  }

  @override
  String downloadHttpError(int code) {
    return 'The server returned HTTP error $code. You can try again.';
  }

  @override
  String downloadQueueActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloads in progress',
      one: '$count download in progress',
    );
    return '$_temp0';
  }

  @override
  String downloadQueueSummary(int finished, int failed) {
    return '$finished finished · $failed to retry';
  }

  @override
  String get downloadNeedsAttention => 'Some downloads need attention';

  @override
  String get downloadManage => 'Track transfers and manage history';

  @override
  String get downloadActionFailed =>
      'This action is unavailable right now. Please try again shortly.';

  @override
  String get downloadBackgroundHint =>
      'You can close this window: downloads will continue.';

  @override
  String get downloadQueueActions => 'Manage queue';

  @override
  String get downloadFilterAll => 'All';

  @override
  String get downloadFilterActive => 'Active';

  @override
  String get downloadFilterFailed => 'Failed';

  @override
  String get downloadFilterFinished => 'Finished';

  @override
  String get downloadQueueUpToDate => 'No pending transfers';

  @override
  String get downloadClearHistory => 'Clear history';

  @override
  String get downloadEmptyFilter => 'Nothing in this category';

  @override
  String get downloadEmptyFilterHint =>
      'Check the other categories to find your downloads.';

  @override
  String get downloadEmptyHint =>
      'Download a track or folder from your servers to listen offline. Your HTTP/WebDAV transfers will appear here.';

  @override
  String get downloadBrowseServers => 'Browse servers';

  @override
  String get downloadShowAll => 'Show all';

  @override
  String get downloadIndexing => 'Adding to library…';

  @override
  String get downloadTransferComplete => 'Transfer complete';

  @override
  String get downloadMoreActions => 'Download options';

  @override
  String get downloadMissingHint =>
      'This file is no longer available at this location on the server.';

  @override
  String get downloadFailedHint =>
      'Check your connection and server access, then try again.';

  @override
  String get downloadViewQueue => 'View downloads';

  @override
  String get downloadHistoryHint =>
      'Clearing removes completed or canceled transfers from this list. Your music is kept.';

  @override
  String get actionNext => 'Next';

  @override
  String get actionPause => 'Pause';

  @override
  String get actionPlay => 'Play';

  @override
  String get actionPrevious => 'Previous';

  @override
  String get addFavorite => 'Add to favorites';

  @override
  String get addMyMusic => 'Add my music';

  @override
  String get addServer => 'Add a server';

  @override
  String get addToPlaylist => 'Add to playlist';

  @override
  String get addToQueue => 'Add to queue';

  @override
  String addTrackTitle(String title) {
    return 'Add “$title”';
  }

  @override
  String get addTracks => 'Add tracks';

  @override
  String addTracksTitle(String tracks) {
    return 'Add $tracks';
  }

  @override
  String addedCount(int count) {
    return '$count added';
  }

  @override
  String addedToPlaylist(int count, String playlist) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks added to “$playlist”.',
      one: '$count track added to “$playlist”.',
    );
    return '$_temp0';
  }

  @override
  String addedToQueue(int count) {
    return 'Added to queue.';
  }

  @override
  String get allOnPhone => 'All on this phone';

  @override
  String get allTracks => 'All tracks';

  @override
  String alreadyDownloading(String name) {
    return '$name is already downloading.';
  }

  @override
  String get audioChannelName => 'Audio playback';

  @override
  String get audioOutput => 'Play on another device';

  @override
  String get audioOutputUnavailable => 'Couldn’t open the audio output picker.';

  @override
  String get audioPermissionDenied =>
      'MusicStream needs access to your audio files to import a folder.';

  @override
  String get automaticLyrics => 'Automatic lyrics';

  @override
  String get automaticLyricsHint =>
      'During playback, sends the track’s metadata to LRCLIB when its lyrics are not saved yet.';

  @override
  String get availableOffline => 'Available offline';

  @override
  String get availableOfflineHint =>
      'Your tracks stay in the app’s private storage';

  @override
  String baselineBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks recorded.',
      one: '$count track recorded.',
    );
    return '$_temp0 Future scans will only report new additions.';
  }

  @override
  String get baselineCreated => 'Baseline created';

  @override
  String get cancel => 'Cancel';

  @override
  String get cancelAll => 'Cancel all';

  @override
  String cancelAllBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count running or pending downloads will be canceled.',
      one: '$count running or pending download will be canceled.',
    );
    return '$_temp0 Tracks already imported are kept.';
  }

  @override
  String get cancelAllTitle => 'Cancel everything?';

  @override
  String get chooseJsonFile => 'Choose a JSON file';

  @override
  String get clearFilter => 'Clear filter';

  @override
  String get clearFinished => 'Clear finished';

  @override
  String get clearRecentSearches => 'Clear';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get clearSelection => 'Clear selection';

  @override
  String get close => 'Close';

  @override
  String collectionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count collections',
      one: '$count collection',
    );
    return '$_temp0';
  }

  @override
  String get connectCollectionBody =>
      'Browse a WebDAV, HTTP or FTP server, then keep your favorite tracks offline.';

  @override
  String get connectCollectionTitle => 'Connect your\ncollection';

  @override
  String get continueAction => 'Continue';

  @override
  String get continueInBackground => 'Continue in background';

  @override
  String get create => 'Create';

  @override
  String get createPlaylist => 'Create a playlist';

  @override
  String get delete => 'Delete';

  @override
  String deleteDownloadsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'The $count selected tracks will be deleted from MusicStream on this phone.',
      one: 'The selected track will be deleted from MusicStream on this phone.',
    );
    return '$_temp0';
  }

  @override
  String get deleteDownloadsTitle => 'Delete downloads?';

  @override
  String get deleteDownloadsTooltip => 'Remove downloads from this phone';

  @override
  String get deleteFailed => 'Deletion failed. Please try again.';

  @override
  String get deleteFromPhone => 'Delete from phone';

  @override
  String get deleteIncludesLegacy =>
      'This includes the older tracks you chose.';

  @override
  String get deleteKeepsLocal => 'Local imports are kept.';

  @override
  String deletePlaylistBody(String name) {
    return '“$name” will be deleted. Your tracks will be kept.';
  }

  @override
  String get deletePlaylistTitle => 'Delete playlist?';

  @override
  String deleteServerBody(String name) {
    return '“$name”, its saved password and its new-album baseline will be deleted. Its tracks that are not downloaded will leave the library; downloaded ones stay.';
  }

  @override
  String get deleteServerTitle => 'Delete this server?';

  @override
  String deleteTracksBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'The tracks and their related files will be deleted from MusicStream on this phone. The original files are kept.',
      one:
          'The track and its related files will be deleted from MusicStream on this phone. The original file is kept.',
    );
    return '$_temp0';
  }

  @override
  String deleteTracksTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete these $count tracks?',
      one: 'Delete this track?',
    );
    return '$_temp0';
  }

  @override
  String deletedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks deleted from this phone.',
      one: '$count track deleted from this phone.',
    );
    return '$_temp0';
  }

  @override
  String get description => 'Description';

  @override
  String get deviceMedia => 'Device media';

  @override
  String deviceMediaCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks from this phone',
      one: '$count track from this phone',
    );
    return '$_temp0';
  }

  @override
  String get deviceMediaHint =>
      'Adds the tracks already on this phone, without copying them.';

  @override
  String get deviceMediaPermission =>
      'MusicStream needs access to your audio files to read this phone’s media.';

  @override
  String get deviceMediaRescan => 'Scan again';

  @override
  String get deviceMediaScanning => 'Looking for tracks on this phone…';

  @override
  String deviceMediaSummary(int added, int removed) {
    return '$added added · $removed removed';
  }

  @override
  String get deviceTrackBadge => 'On device';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get done => 'Done';

  @override
  String get download => 'Download';

  @override
  String get downloadFailed => 'Download failed.';

  @override
  String get downloadFolder => 'Download the whole folder';

  @override
  String downloadProgress(int current, int total) {
    return 'Downloading $current / $total';
  }

  @override
  String downloadTitle(String name) {
    return 'Download “$name”';
  }

  @override
  String downloadingTracks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Downloading $count tracks…',
      one: 'Downloading $count track…',
    );
    return '$_temp0';
  }

  @override
  String get downloads => 'Downloads';

  @override
  String get edit => 'Edit';

  @override
  String get editPlaylist => 'Edit playlist';

  @override
  String get emptyHeadline => 'Your music deserves\na beautiful home.';

  @override
  String get emptyHistoryBody =>
      'Tracks you listen to long enough will show up here.';

  @override
  String get emptyHistoryTitle => 'Your history is still empty';

  @override
  String get emptyLibraryBody =>
      'Add your tracks: they stay private, available offline and organized automatically.';

  @override
  String get emptyLibraryTitle => 'Bring your\nlibrary to life';

  @override
  String get emptyPlayerHint =>
      'Pick a track from your library to get started.';

  @override
  String get emptyPlayerTitle => 'Ready to groove?';

  @override
  String get emptyPlaylist => 'This playlist is empty';

  @override
  String get emptyPlaylistsBody =>
      'Group your tracks to find them and play them in order.';

  @override
  String get emptyPlaylistsTitle => 'Create your first playlist';

  @override
  String get enable => 'Turn on';

  @override
  String get encryptedSync => 'Encrypted sync';

  @override
  String get encryptedSyncHint => 'Metadata only, never your audio files';

  @override
  String get enrichLibrary => 'Grow your library';

  @override
  String fadeMilliseconds(int milliseconds) {
    return '$milliseconds ms';
  }

  @override
  String get fadeOff => 'Off';

  @override
  String get fadeSecond => '1 s';

  @override
  String get fades => 'Playback fades';

  @override
  String get fadesHint => 'Smooths play, pause and track changes';

  @override
  String get favorites => 'Favorites';

  @override
  String get fileReadFailed => 'Unable to read this file.';

  @override
  String get filterFolder => 'Filter this folder';

  @override
  String get folder => 'Folder';

  @override
  String folderConnectionLost(String stage) {
    return 'Connection lost during $stage of the folder.';
  }

  @override
  String folderFailed(String stage) {
    return 'Unable to finish $stage of the folder.';
  }

  @override
  String folderHttpError(int status, String stage) {
    return 'The server returned HTTP error $status during $stage of the folder.';
  }

  @override
  String folderQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks added.',
      one: '$count track added.',
    );
    return '$_temp0 You can close this window: the download continues in the background.';
  }

  @override
  String get folderReadFailed => 'Unable to read the folder contents.';

  @override
  String get folderTooLarge => 'The folder contains too many tracks.';

  @override
  String get ftpAddress => 'FTP address';

  @override
  String get ftpUnencrypted =>
      'FTP sends credentials and files without encryption.';

  @override
  String get goodAfternoon => 'Good afternoon';

  @override
  String get goodEvening => 'Good evening';

  @override
  String get goodMorning => 'Good morning';

  @override
  String get headline => 'What would you like\nto hear?';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get privacyPolicyHint => 'Read how MusicStream handles your data';

  @override
  String get pairSignInWithPhone => 'Sign in with your phone';

  @override
  String get pairQrTitle => 'Scan with your phone';

  @override
  String get pairQrHint =>
      'On your phone, open Settings → Encrypted sync → Connect a computer, then scan this code. If sync is already enabled on the phone, the PC will also be unlocked automatically.';

  @override
  String get pairWaiting => 'Waiting for your phone…';

  @override
  String get pairConnectComputer => 'Connect a computer';

  @override
  String get pairConnectComputerHint =>
      'Scan the QR code shown on the computer. If sync is unlocked, its key will be sent encrypted.';

  @override
  String get pairScanTitle => 'Scan the QR code';

  @override
  String get pairConfirmTitle => 'Sign in this computer?';

  @override
  String get pairConfirmBody =>
      'It will be signed in to your account and, if sync is unlocked, receive its key encrypted. Only continue if you started this on your own computer.';

  @override
  String get pairConfirm => 'Connect';

  @override
  String get pairDone => 'Computer connected.';

  @override
  String get pairGoogleOnly =>
      'This only works with an account signed in through Google.';

  @override
  String get pairInvalidCode => 'This is not a MusicStream code.';

  @override
  String get pairExpired => 'The code expired. Try again.';

  @override
  String get pairFailed => 'Pairing failed. Try again.';

  @override
  String get hidePassphrase => 'Hide passphrase';

  @override
  String get homeWidget => 'Home screen widget';

  @override
  String get homeWidgetAdd => 'Add';

  @override
  String get homeWidgetHint =>
      'Current track and playback controls on your home screen.';

  @override
  String get homeWidgetUnsupported =>
      'Your launcher cannot add it directly: add the MusicStream widget from the widget list.';

  @override
  String get httpAddress => 'HTTPS or HTTP address';

  @override
  String get identifiedDownloads => 'Identified downloads';

  @override
  String get importAction => 'Import';

  @override
  String importAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks added',
      one: '$count track added',
    );
    return '$_temp0';
  }

  @override
  String get importChooseFiles => 'Choose files';

  @override
  String get importChooseFilesHint => 'Select one or more tracks';

  @override
  String get importChooseFolder => 'Choose a folder';

  @override
  String get importChooseFolderHint =>
      'Adds every track in the folder and its subfolders';

  @override
  String get importFailed => 'Import failed. Please try again.';

  @override
  String importFailures(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count failures',
      one: '$count failure',
    );
    return '$_temp0';
  }

  @override
  String get importJsonFile => 'Import a JSON file';

  @override
  String get importLrc => 'Import .lrc';

  @override
  String importProgress(int completed, int total) {
    return 'Importing $completed / $total…';
  }

  @override
  String get importSheetTitle => 'Add music';

  @override
  String importSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count already present',
      one: '$count already present',
    );
    return '$_temp0';
  }

  @override
  String get importTracks => 'Import tracks';

  @override
  String get importTracksFirst => 'Import some tracks into the library first.';

  @override
  String get importing => 'Importing…';

  @override
  String get includeLegacy => 'Include older ones';

  @override
  String get invalidJson => 'The JSON content is invalid.';

  @override
  String get language => 'Language';

  @override
  String get languageHint => 'Follow the device or pick a language';

  @override
  String legacyTracksBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks added before this version have no recorded origin.',
      one: '$count track added before this version has no recorded origin.',
    );
    return '$_temp0 Only include them if you know they all come from the server: an older local import would be deleted too.';
  }

  @override
  String get legacyTracksTitle => 'Older tracks';

  @override
  String get libraryUpToDate => 'Library up to date';

  @override
  String get localByDefault => 'Local by default';

  @override
  String get localByDefaultHint => 'No files, local paths or secrets are sent';

  @override
  String get lyrics => 'Lyrics';

  @override
  String get lyricsAutoBody =>
      'For tracks without saved lyrics, MusicStream will send their title, artist, album and duration to LRCLIB when they play. You can change this in Settings.';

  @override
  String get lyricsAutoTitle => 'Find lyrics automatically?';

  @override
  String get lyricsEmpty =>
      'No lyrics found. Import an .lrc file or search again.';

  @override
  String get lyricsImportEmpty => 'The lyrics file is empty.';

  @override
  String get lyricsImportFailed => 'Unable to import this .lrc file.';

  @override
  String get lyricsMissingMetadata =>
      'A title and an artist are required to search for lyrics.';

  @override
  String get lyricsNotFoundOnline => 'No lyrics found on LRCLIB.';

  @override
  String lyricsOf(String title) {
    return 'Lyrics for $title';
  }

  @override
  String get lyricsPrivacyHint =>
      'Searching sends the title, artist, album and duration to LRCLIB.';

  @override
  String lyricsRateLimitAfter(String time) {
    return 'LRCLIB is limiting requests. Try again after $time.';
  }

  @override
  String get lyricsRateLimitLater =>
      'LRCLIB is temporarily limiting requests. Try again later.';

  @override
  String lyricsRateLimitSeconds(int seconds) {
    return 'LRCLIB is limiting requests. Try again in $seconds seconds.';
  }

  @override
  String get lyricsReadFailed => 'Unable to read the saved lyrics.';

  @override
  String get lyricsSearchFailed =>
      'Search failed. Check your connection and try again.';

  @override
  String get lyricsSynchronized =>
      'Synced with playback • tap a line to jump to it';

  @override
  String get lyricsUnsynchronized => 'Unsynced lyrics';

  @override
  String get modeAlbums => 'Albums';

  @override
  String get modeArtists => 'Artists';

  @override
  String get modeGenres => 'Genres';

  @override
  String get modeHistory => 'History';

  @override
  String get modePlaylists => 'Playlists';

  @override
  String get modeTracks => 'Tracks';

  @override
  String get moreActions => 'More actions';

  @override
  String get name => 'Name';

  @override
  String get navLibrary => 'Library';

  @override
  String get navPlayer => 'Playing';

  @override
  String get navServers => 'Servers';

  @override
  String get navSettings => 'Settings';

  @override
  String get newAlbums => 'New albums';

  @override
  String get newPlaylist => 'New playlist';

  @override
  String newTracksCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new tracks:',
      one: '$count new track:',
    );
    return '$_temp0';
  }

  @override
  String get noCompatibleTracks => 'No compatible tracks in this folder.';

  @override
  String get noDownloads => 'No downloads.';

  @override
  String get noFilterMatch => 'Nothing matches the filter.';

  @override
  String noNewTracks(int count) {
    return 'No new tracks among the $count items scanned.';
  }

  @override
  String get noResults => 'No results';

  @override
  String get noResultsHint => 'Try another title, artist or album.';

  @override
  String get notNow => 'Not now';

  @override
  String get nothingNewToDownload => 'Nothing new to download.';

  @override
  String get nothingPlaying => 'Nothing is playing.';

  @override
  String notificationCompleteBody(String finished) {
    return '$finished track(s) available offline';
  }

  @override
  String get notificationCompleteTitle => 'Download complete';

  @override
  String notificationErrorBody(String failed, String total) {
    return '$failed failed out of $total';
  }

  @override
  String get notificationErrorTitle => 'Download incomplete';

  @override
  String get notificationPausedTitle => 'Download paused';

  @override
  String get notificationRunningTitle => 'Downloading music';

  @override
  String get nowPlayingLabel => 'NOW PLAYING';

  @override
  String offlineCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks available offline',
      one: '$count track available offline',
    );
    return '$_temp0';
  }

  @override
  String get onPhone => 'On this phone';

  @override
  String get openSettings => 'Settings';

  @override
  String get original => 'Original';

  @override
  String partlyOnPhone(int available, int total) {
    return '$available/$total on this phone';
  }

  @override
  String get password => 'Password';

  @override
  String get pasteConfiguration => 'Paste a configuration';

  @override
  String get pasteJson => 'Paste JSON content';

  @override
  String get pause => 'Pause';

  @override
  String get personalServers => 'Personal servers';

  @override
  String get personalServersHint =>
      'WebDAV, HTTP and FTP, with credentials in the system keystore';

  @override
  String get pickMusicFolder => 'Choose a music folder';

  @override
  String get playAll => 'Play all';

  @override
  String get playCollection => 'Play collection';

  @override
  String get playFolder => 'Play folder';

  @override
  String get playNext => 'Play next';

  @override
  String get playThisFolder => 'Play this folder';

  @override
  String get playingNext => 'Playing next.';

  @override
  String playlistCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count playlists',
      one: '$count playlist',
    );
    return '$_temp0';
  }

  @override
  String get playlistTracks => 'Playlist tracks';

  @override
  String get preparingPlayback => 'Preparing playback…';

  @override
  String queueButton(int count) {
    return 'Play queue ($count)';
  }

  @override
  String queuedForDownload(String name) {
    return '$name added to background downloads.';
  }

  @override
  String queueingTracks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Adding $count tracks to the queue…',
      one: 'Adding $count track to the queue…',
    );
    return '$_temp0';
  }

  @override
  String get recentSearches => 'Recent searches';

  @override
  String get recentlyAdded => 'Recently added';

  @override
  String get recentlyPlayed => 'Recently played';

  @override
  String get removeFavorite => 'Remove from favorites';

  @override
  String get removeFromPlaylist => 'Remove from playlist';

  @override
  String get removeFromQueue => 'Remove from queue';

  @override
  String get removedFromPlaylist => 'Removed from playlist.';

  @override
  String get reorder => 'Reorder';

  @override
  String get reorderHint => 'Drag the handles to change the order.';

  @override
  String get repeatOff => 'Turn off repeat';

  @override
  String get repeatQueue => 'Repeat queue';

  @override
  String get repeatTrack => 'Repeat this track';

  @override
  String get resume => 'Resume';

  @override
  String get retry => 'Retry';

  @override
  String get retryFailed => 'Retry failed';

  @override
  String get save => 'Save';

  @override
  String get scanFailed => 'Unable to scan this server right now.';

  @override
  String get scanNewAlbums => 'Look for new albums';

  @override
  String get scanningFolder => 'Scanning folder…';

  @override
  String get searchAgain => 'Search again';

  @override
  String get searchHint => 'Search your music';

  @override
  String get sectionAppearance => 'APPEARANCE';

  @override
  String get sectionConnections => 'CONNECTIONS';

  @override
  String get sectionLibrary => 'LIBRARY';

  @override
  String get sectionPlayback => 'PLAYBACK';

  @override
  String get sectionPrivacy => 'PRIVACY';

  @override
  String get selectAll => 'Select all';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get serverAlreadyConfigured => 'This server is already configured.';

  @override
  String get serverConnectionFailed =>
      'Connection failed. Check the address and credentials.';

  @override
  String get serverRoot => 'Server root';

  @override
  String get serversHeadline => 'Your music,\nwherever it lives.';

  @override
  String serversImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count servers imported.',
      one: '$count server imported.',
    );
    return '$_temp0';
  }

  @override
  String get settingsHeadline => 'At your own pace.';

  @override
  String get settingsTagline => 'A private, local library ready to follow you.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get showAll => 'Show all';

  @override
  String get showPassphrase => 'Show passphrase';

  @override
  String get showVisualizer => 'Show sound waves';

  @override
  String get shuffle => 'Shuffle';

  @override
  String get shuffleDisable => 'Turn off shuffle';

  @override
  String get shuffleEnable => 'Turn on shuffle';

  @override
  String get shufflePlay => 'Shuffle play';

  @override
  String sizeKilobytes(String size) {
    return '$size KB';
  }

  @override
  String sizeMegabytes(String size) {
    return '$size MB';
  }

  @override
  String get sleepTimer => 'Sleep timer';

  @override
  String get sleepTimerAtTrackEnd => 'Pausing at the end of the track';

  @override
  String get sleepTimerEndOfTrack => 'At the end of the track';

  @override
  String sleepTimerMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get sleepTimerOff => 'Off';

  @override
  String sleepTimerRemaining(String time) {
    return 'Pausing in $time';
  }

  @override
  String get sortAlbum => 'Album';

  @override
  String get sortArtist => 'Artist';

  @override
  String sortBy(String sort) {
    return 'Sort by $sort';
  }

  @override
  String get sortRecent => 'Recently added';

  @override
  String get sortTitle => 'Title';

  @override
  String sourceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources',
      one: '$count source',
    );
    return '$_temp0';
  }

  @override
  String get stageFtp => 'the FTP transfer';

  @override
  String get stageInventory => 'the listing';

  @override
  String get stageQueue => 'queueing';

  @override
  String get statusCanceled => 'Canceled';

  @override
  String get statusComplete => 'Available offline';

  @override
  String get statusEnqueued => 'Waiting';

  @override
  String get statusFailed => 'Download failed';

  @override
  String statusFailedWithReason(String reason) {
    return 'Failed: $reason';
  }

  @override
  String get statusNotFound => 'File not found';

  @override
  String get statusPaused => 'Paused';

  @override
  String get statusRunning => 'Downloading';

  @override
  String get statusWaitingToRetry => 'Waiting to retry';

  @override
  String get streamFailed => 'Unable to play from the server.';

  @override
  String get streamFromServer => 'Stream from the server';

  @override
  String get supportedFormats => 'MP3, M4A, M4B, AAC, FLAC, OGG, OPUS and WAV';

  @override
  String get syncActive => 'On';

  @override
  String get syncAuthEmailInUse => 'An account already uses this email.';

  @override
  String get syncAuthFailed => 'Sign-in failed.';

  @override
  String get syncAuthInvalidCredentials =>
      'Wrong email or account password. The passphrase is not used here. Account created with Google: sign in with your phone.';

  @override
  String get syncAuthInvalidEmail => 'Invalid email address.';

  @override
  String get syncAuthNetwork => 'No network connection.';

  @override
  String get syncAuthTooManyRequests => 'Too many attempts. Try again later.';

  @override
  String get syncAuthWeakPassword =>
      'Password too weak (at least 6 characters).';

  @override
  String get syncConflict =>
      'Another device is syncing at the same time. Try again.';

  @override
  String get syncCreateAccount => 'Create account';

  @override
  String get syncDisable => 'Turn off on this device';

  @override
  String get syncDone => 'Sync complete.';

  @override
  String get syncEmail => 'Email address';

  @override
  String get syncEnable => 'Turn on and sync';

  @override
  String get syncExistingPassphraseStep =>
      'Enter the passphrase already used on your other devices to decrypt this account\'s data.';

  @override
  String get syncExplanation =>
      'Favorites, plays, playlists and servers (with their passwords) are encrypted on this phone with your passphrase, then saved to your MusicStream account. The server never sees their content, and your audio files are never sent.';

  @override
  String get syncFailed => 'Sync failed. Check your connection.';

  @override
  String get syncForgotPassword => 'Forgot password?';

  @override
  String get syncHistoryEmpty => 'No sync recorded yet.';

  @override
  String syncHistoryFavorites(int count) {
    return 'Favorites updated: $count';
  }

  @override
  String get syncHistoryNoChanges => 'No change';

  @override
  String syncHistoryPlays(int count) {
    return 'Listening history updated: $count';
  }

  @override
  String get syncHistoryPlaylists => 'Playlists updated';

  @override
  String syncHistoryPositionDownloaded(String title, String position) {
    return 'Position received: $title — $position';
  }

  @override
  String syncHistoryPositionUploaded(String title, String position) {
    return 'Position sent: $title — $position';
  }

  @override
  String get syncHistoryServers => 'Servers updated';

  @override
  String get syncHistoryTitle => 'Recent syncs';

  @override
  String syncLastRun(String date) {
    return 'Last synced: $date';
  }

  @override
  String get syncNever => 'Never synced';

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncOr => 'or';

  @override
  String get syncPassphrase => 'Passphrase';

  @override
  String get syncContinueInBrowser => 'Finish signing in in your browser.';

  @override
  String get syncNewPassphrase => 'New passphrase';

  @override
  String get syncChangePassphrase => 'Change passphrase';

  @override
  String get syncChangePassphraseBody =>
      'The old one is not needed and nothing is lost. Your other devices will ask for the new one.';

  @override
  String get syncChangePassphraseAction => 'Change';

  @override
  String get syncPassphraseChanged =>
      'The passphrase was changed on another device. Open encrypted sync and enter the new one.';

  @override
  String get syncForgotPassphrase => 'Forgot your passphrase?';

  @override
  String get syncForgotPassphraseBody =>
      'Nobody can recover it, but you can choose another one.\n\nAnother device still syncs: on that device, open Settings → Encrypted sync → Change passphrase, then enter the new one here. Nothing is lost.\n\nNo other device syncs: start over from this one.';

  @override
  String get syncStartOver => 'Start over from this device';

  @override
  String get syncStartOverBody =>
      'The account’s synced data will be permanently replaced with this device’s: favorites, plays, positions, playlists and servers. Anything that only exists in the account will be lost. Your audio files are not affected.';

  @override
  String get syncStartOverAction => 'Replace everything';

  @override
  String get syncPassphraseConfirm => 'Confirm passphrase';

  @override
  String get syncPassphraseHint =>
      'At least 8 characters. Use the same one on every device: it cannot be recovered.';

  @override
  String get syncPassphraseMismatch => 'The two passphrases do not match.';

  @override
  String get syncPassphraseStep =>
      'Choose the passphrase that encrypts your data. It is separate from the account password and is used on every device.';

  @override
  String get syncPassphraseTooShort => 'Use at least 8 characters.';

  @override
  String get syncPassword => 'Password';

  @override
  String get syncResetSent => 'Password reset email sent.';

  @override
  String get syncSignIn => 'Sign in';

  @override
  String get syncSignInGoogle => 'Continue with Google';

  @override
  String get syncSignOut => 'Sign out';

  @override
  String syncSignedInAs(String account) {
    return 'Signed in: $account';
  }

  @override
  String get syncTitle => 'Encrypted sync';

  @override
  String get syncUnlock => 'Decrypt and sync';

  @override
  String get syncUnavailable => 'Sync is not set up in this build of the app.';

  @override
  String get syncWrongPassphrase =>
      'This passphrase does not open this account\'s synced data.';

  @override
  String get theme => 'Theme';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeHint => 'Follow the device or force a mode';

  @override
  String get themeLight => 'Light';

  @override
  String get themeSystem => 'System';

  @override
  String trackCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks',
      one: '$count track',
    );
    return '$_temp0';
  }

  @override
  String get trackOptions => 'Track options';

  @override
  String tracksSortedBy(String tracks, String sort) {
    return '$tracks · $sort';
  }

  @override
  String get translate => 'Translate';

  @override
  String get translateLyricsHint =>
      'The lyrics will be sent to MyMemory. The translation is kept on this device.';

  @override
  String get translateLyricsTitle => 'Translate lyrics';

  @override
  String get translationFailed =>
      'Translation failed. Check your connection and try again.';

  @override
  String translationLanguage(String language) {
    return 'Translation: $language';
  }

  @override
  String get translationLineTooLong => 'A line is too long to translate.';

  @override
  String get translationRateLimited =>
      'MyMemory is temporarily limiting translations. Try again later.';

  @override
  String get translationUnavailable =>
      'Translation failed (network or service unavailable).';

  @override
  String get undo => 'Undo';

  @override
  String get unknownAlbum => 'Unknown album';

  @override
  String get unknownArtist => 'Unknown artist';

  @override
  String get unknownGenre => 'Unknown genre';

  @override
  String get untitledTrack => 'Untitled track';

  @override
  String get upNext => 'Up next';

  @override
  String get usernameOptional => 'Username (optional)';

  @override
  String volumePercent(int percent) {
    return '$percent%';
  }

  @override
  String get widgetIdle => 'Nothing playing';

  @override
  String get yourFavorites => 'Your favorites';

  @override
  String get yourLibrary => 'YOUR LIBRARY';

  @override
  String get yourPlaylists => 'Your playlists';

  @override
  String get yourSources => 'YOUR SOURCES';

  @override
  String get serverNameRequired => 'Enter a name for this server';

  @override
  String get serverAddressInvalidHttp =>
      'Enter an address starting with http:// or https://, without a username or password';

  @override
  String get serverAddressInvalidFtp =>
      'Enter an address starting with ftp://, without a username or password';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get testingConnection => 'Testing connection…';

  @override
  String get connectionTestFailed =>
      'Could not reach the server. Check the address and credentials, or save anyway.';

  @override
  String connectionTestFailedStatus(int status) {
    return 'The server answered with HTTP $status. Check the address and credentials, or save anyway.';
  }

  @override
  String get saveAnyway => 'Save anyway';

  @override
  String get updateAvailableTitle => 'Update available';

  @override
  String get updateAvailableBody =>
      'A new version of MusicStream is available on Google Play. Update to get the latest fixes and features.';

  @override
  String get updateAction => 'Update';

  @override
  String get updateLater => 'Later';

  @override
  String get addServerHint =>
      'Connect a WebDAV, HTTP or FTP server. The connection is tested before the server is saved.';

  @override
  String get saveAndTest => 'Test and save';

  @override
  String unsupportedFlac(String title) {
    return 'FLAC can’t be played on this device: “$title” was paused. Try an MP3, AAC or Opus file instead.';
  }

  @override
  String get modeAudiobooks => 'Audiobooks';

  @override
  String get chapters => 'Chapters';

  @override
  String chapterDefault(int number) {
    return 'Chapter $number';
  }

  @override
  String get rewind30 => 'Back 30 seconds';

  @override
  String get forward30 => 'Forward 30 seconds';

  @override
  String get playbackSpeed => 'Playback speed';

  @override
  String get audiobooksEmpty =>
      'No audiobooks. M4B files and “Audiobook” genres show up here.';

  @override
  String get syncPositionTitle => 'Progress found on another device';

  @override
  String syncPositionBody(String title) {
    return '“$title” has a different position in sync.';
  }

  @override
  String syncPositionRemote(String position, String date) {
    return 'Sync: $position\n$date';
  }

  @override
  String syncPositionLocal(String position, String date) {
    return 'This device: $position\n$date';
  }

  @override
  String get syncPositionNoDate => 'unknown date';

  @override
  String get syncPositionIgnore => 'Ignore';

  @override
  String get syncPositionKeepLocal => 'Keep here';

  @override
  String get syncPositionUseRemote => 'Resume from sync';

  @override
  String chapterPosition(int number, int total) {
    return 'Chapter $number/$total';
  }

  @override
  String audiobookOverall(int percent, String remaining) {
    return '$percent% of the book · $remaining left';
  }

  @override
  String get previousChapter => 'Previous chapter';

  @override
  String get nextChapter => 'Next chapter';

  @override
  String get sleepTimerEndOfChapter => 'End of chapter';

  @override
  String get sleepTimerEndOfBook => 'End of book';

  @override
  String noResultsFor(String query) {
    return 'No results for “$query”';
  }

  @override
  String audiobookChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '$count chapter',
    );
    return '$_temp0';
  }

  @override
  String audiobookBookCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count books',
      one: '$count book',
    );
    return '$_temp0';
  }

  @override
  String audiobookProgress(int percent) {
    return '$percent% listened';
  }

  @override
  String get audiobookResume => 'Resume';

  @override
  String get audiobookListen => 'Listen';

  @override
  String get audiobookFinished => 'Finished';

  @override
  String get audiobooksInProgress => 'Continue listening';

  @override
  String get audiobooksAll => 'All books';

  @override
  String get importDeviceMedia => 'Music on this phone';

  @override
  String get importDeviceMediaEnabled => 'Already on: look for new tracks';

  @override
  String get importFromServer => 'From a server';

  @override
  String get importFromServerHint => 'WebDAV, HTTP or FTP: stream or download';

  @override
  String get libraryMoreOptions => 'More options';

  @override
  String get deleteDownloadsMenu => 'Delete downloads…';

  @override
  String get syncSignedIn => 'Signed in';

  @override
  String get variousArtists => 'Various artists';

  @override
  String albumCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count albums',
      one: '$count album',
    );
    return '$_temp0';
  }

  @override
  String artistCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count artists',
      one: '$count artist',
    );
    return '$_temp0';
  }

  @override
  String genreCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count genres',
      one: '$count genre',
    );
    return '$_temp0';
  }

  @override
  String get favoritesEmpty => 'No favorites yet';

  @override
  String get favoritesEmptyHint => 'Tap ♡ on a track to find it here.';

  @override
  String get goToAlbum => 'Go to album';

  @override
  String get goToArtist => 'Go to artist';

  @override
  String get importServersTitle => 'Import servers';

  @override
  String get importServersHint =>
      'A JSON file or text exported from MusicStream or written by hand.';

  @override
  String get serverMoreOptions => 'Server options';

  @override
  String get continueLabel => 'Continue';

  @override
  String get visualizerPermissionTitle => 'Show sound waves';

  @override
  String get visualizerPermissionBody =>
      'To draw the waves, Android asks for the “record audio” permission. MusicStream does not use the microphone: it only analyses the sound it plays, without recording or sending anything.';

  @override
  String get downloadThisFolder => 'Download this folder';

  @override
  String get pickerHeading => 'Add to playlist';

  @override
  String get pickerSearch => 'Title, artist or album';

  @override
  String pickerSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected',
      one: '$count selected',
      zero: 'None selected',
    );
    return '$_temp0';
  }

  @override
  String pickerAdd(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count',
      one: 'Add $count',
    );
    return '$_temp0';
  }

  @override
  String get navHome => 'Home';

  @override
  String get navBack => 'Go back';

  @override
  String get navForward => 'Go forward';

  @override
  String get libraryCollapse => 'Collapse your library';

  @override
  String get libraryExpand => 'Expand your library';

  @override
  String get libraryAdd => 'Create or import';

  @override
  String get columnTitle => 'Title';

  @override
  String get columnAlbum => 'Album';

  @override
  String get columnAdded => 'Date added';

  @override
  String get columnDuration => 'Duration';

  @override
  String get kindAlbum => 'Album';

  @override
  String get kindArtist => 'Artist';

  @override
  String get kindGenre => 'Genre';

  @override
  String get kindPlaylist => 'Playlist';

  @override
  String get kindAudiobook => 'Audiobook';

  @override
  String get mute => 'Mute';

  @override
  String get unmute => 'Unmute';

  @override
  String get queue => 'Queue';

  @override
  String get nowPlayingView => 'Now playing';

  @override
  String get closePanel => 'Close panel';

  @override
  String get deleteFromLibrary => 'Delete from library';

  @override
  String get searchPrompt => 'Search for a track, artist, album or playlist.';

  @override
  String get collectionGone => 'There is nothing here any more.';

  @override
  String get sidebarNoPlaylists => 'Your playlists will appear here.';

  @override
  String get serverRefresh => 'Refresh from the server';

  @override
  String get serverRefreshing => 'Reading the server…';

  @override
  String get serverRefreshFailed =>
      'Server out of reach: the library was not refreshed.';

  @override
  String get connectServer => 'Connect a server';

  @override
  String get emptyDesktopBody =>
      'Connect a server: all its music shows up here and streams, with nothing to download.';

  @override
  String get keepOnComputer => 'Download to this computer';

  @override
  String get onThisComputer => 'Downloaded to this computer';

  @override
  String get removeFromComputer => 'Remove from this computer';

  @override
  String removedFromComputer(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count copies removed. The tracks still stream.',
      one: 'Copy removed. The track still streams.',
    );
    return '$_temp0';
  }

  @override
  String trackUnavailable(String title) {
    return '“$title” is out of reach: no copy on this computer and no answer from the server.';
  }

  @override
  String get guideOpen => 'Recap and characters';

  @override
  String get guideStory => 'Recap';

  @override
  String get guideCharacters => 'Characters';

  @override
  String get guideDead => 'Dead';

  @override
  String get guideScenes => 'Scenes';

  @override
  String get guideCharacterPrevious => 'Previous character';

  @override
  String get guideCharacterNext => 'Next character';

  @override
  String get guideSceneEarlier => 'Previous scene';

  @override
  String get guideSceneLater => 'Next scene';

  @override
  String get guideLastChapter => 'In the previous chapter';

  @override
  String get guideStorySoFar => 'The story so far';

  @override
  String get guideByChapter => 'Chapter by chapter';

  @override
  String get guideTooEarly => 'Nothing to tell yet: keep listening.';

  @override
  String get sleepReturnTitle => 'Fell asleep?';

  @override
  String sleepReturnText(String place) {
    return 'Timer started at: $place';
  }

  @override
  String get sleepReturnAction => 'Go back there';

  @override
  String get previouslyTitle => 'Previously…';

  @override
  String previouslyText(int days) {
    return 'Last heard $days days ago';
  }

  @override
  String get previouslyAction => 'Recap';

  @override
  String get bookmarks => 'Bookmarks';

  @override
  String get bookmarkAdd => 'Bookmark this moment';

  @override
  String get bookmarksEmpty => 'No bookmarks in this book yet.';

  @override
  String get bookmarkNote => 'Note';

  @override
  String get bookmarkNoteHint => 'Optional';

  @override
  String get bookmarkEditNote => 'Edit the note';

  @override
  String get bookmarkDelete => 'Delete';

  @override
  String get guideWords => 'Glossary';

  @override
  String get guideWordsSearch => 'Find a word';

  @override
  String get guideMap => 'Map';

  @override
  String get guideMapFull => 'Full screen';

  @override
  String get guideText => 'Text';

  @override
  String get guideTextFollow => 'Follow the voice';

  @override
  String get guideTextFailed => 'The text could not be loaded.';

  @override
  String get guideTextRetry => 'Try again';

  @override
  String get slideshow => 'Slideshow';

  @override
  String get slideshowPicture => 'Picture';
}
