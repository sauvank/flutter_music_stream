import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/audiobook.dart';
import '../models/music_playlist.dart';
import '../models/music_track.dart';
import '../models/remote_audio_entry.dart';
import '../services/audio_metadata_service.dart';
import '../services/device_media_service.dart';
import '../services/library_service.dart';
import '../services/playlist_service.dart';
import '../services/server_matcher.dart';
import '../services/sync/sync_journal.dart';
import '../services/sync/sync_payload.dart';

typedef LocalImportSummary = ({int added, int skipped, int failed});
typedef DeviceScanSummary = ({int added, int removed, int skipped});

enum TrackSort { title, artist, album, recent }

class LibraryProvider extends ChangeNotifier {
  LibraryProvider(
    this._service,
    this._playlistService, {
    DeviceMediaService? deviceMedia,
    SyncJournal? journal,
  })  : _deviceMedia = deviceMedia ?? DeviceMediaService(),
        _journal = journal ?? SyncJournal();
  final LibraryService _service;
  final PlaylistService _playlistService;
  final DeviceMediaService _deviceMedia;
  final SyncJournal _journal;
  bool deviceMediaEnabled = false;
  final List<MusicTrack> _tracks = [];
  final List<MusicPlaylist> _playlists = [];
  Set<String> _downloadedSourceUris = const {};
  Set<String> _hiddenDeviceUris = {};
  Map<String, String> _sourceAliases = {};
  bool isImporting = false;
  bool isDeleting = false;
  String query = '';
  List<String> _recentSearches = const [];
  bool favoritesOnly = false;
  TrackSort sort = TrackSort.title;

  List<MusicTrack>? _allTracksCache;
  List<MusicTrack>? _tracksCache;
  List<MusicTrack>? _historyCache;
  List<MusicTrack>? _audiobooksCache;
  List<Audiobook>? _audiobookGroupsCache;
  Map<String, MusicTrack>? _byIdCache;
  Map<String, MusicTrack>? _bySourceUriCache;

  List<String>? _streamRoots;

  /// The folders of the servers still connected. Streams from anywhere else
  /// cannot play and are hidden, not forgotten: their favourites and
  /// playlists come back with their server.
  void setStreamRoots(Iterable<Uri> roots) {
    final next = [for (final root in roots) root.toString()];
    if (listEquals(next, _streamRoots)) return;
    _streamRoots = next;
    notifyListeners();
  }

  bool isShown(MusicTrack track) {
    final roots = _streamRoots;
    return roots == null ||
        !track.isStream ||
        roots.any((root) => track.uri.startsWith(root));
  }

  Iterable<MusicTrack> get _shown => _tracks.where(isShown);

  /// Every track that can be shown, whatever the search.
  List<MusicTrack> get allTracks =>
      _allTracksCache ??= List.unmodifiable(_shown);

  /// Same, with the streams hidden for want of their server.
  List<MusicTrack> get storedTracks => List.unmodifiable(_tracks);
  int get trackCount => allTracks.length;
  String get syncDeviceId => _journal.deviceId;
  Set<String> get downloadedSourceUris => _downloadedSourceUris;
  List<MusicTrack> get downloadedTracks => List.unmodifiable(
        _tracks.where((track) => track.source == MusicSource.serverDownload),
      );
  List<MusicTrack> get unknownSourceTracks =>
      List.unmodifiable(_tracks.where((track) => track.source == null));
  List<MusicPlaylist> get playlists => List.unmodifiable(_playlists);
  int get deviceTrackCount =>
      _tracks.where((track) => track.source == MusicSource.deviceMedia).length;

  List<MusicTrack> get listeningHistory => _historyCache ??= List.unmodifiable(
        tracks.where((track) => track.lastPlayedAt != null).toList()
          ..sort((a, b) => b.lastPlayedAt!.compareTo(a.lastPlayedAt!)),
      );

  /// Music views; audiobooks live in [audiobooks] so a shuffle or an album
  /// never runs into an 18-hour book.
  List<MusicTrack> get tracks {
    final cached = _tracksCache;
    if (cached != null) return cached;
    final needle = _fold(query);
    final filtered = _shown.where((track) {
      if (track.isAudiobook) return false;
      if (favoritesOnly && !track.favorite) return false;
      return needle.isEmpty ||
          _fold(track.title).contains(needle) ||
          _fold(track.artist).contains(needle) ||
          _fold(track.album).contains(needle);
    });
    return _tracksCache = List.unmodifiable(sortTracks(filtered, sort));
  }

  /// Audiobooks matching the search, the ones being listened to first.
  List<MusicTrack> get audiobooks => _audiobooksCache ??= List.unmodifiable(
        _shown.where((track) {
          if (!track.isAudiobook) return false;
          final needle = _fold(query);
          return needle.isEmpty ||
              _fold(track.title).contains(needle) ||
              _fold(track.artist).contains(needle) ||
              _fold(track.album).contains(needle);
        }).toList()
          ..sort((a, b) {
            final left = a.lastPlayedAt?.millisecondsSinceEpoch ?? 0;
            final right = b.lastPlayedAt?.millisecondsSinceEpoch ?? 0;
            return right != left
                ? right.compareTo(left)
                : _fold(a.title).compareTo(_fold(b.title));
          }),
      );

  /// [audiobooks] gathered into books, the most recently heard first.
  List<Audiobook> get audiobookGroups =>
      _audiobookGroupsCache ??= List.unmodifiable(Audiobook.group(audiobooks));

  /// Audiobook files in the library, whatever the search.
  int get audiobookCount => _shown.where((track) => track.isAudiobook).length;

  /// Sorts with precomputed accent-insensitive keys; ties keep album order.
  static List<MusicTrack> sortTracks(
    Iterable<MusicTrack> tracks,
    TrackSort sort,
  ) {
    if (sort == TrackSort.recent) {
      return tracks.toList()..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    }
    final keyed = [
      for (final track in tracks)
        (
          key: switch (sort) {
            TrackSort.artist =>
              '${_fold(track.artist)}\u0000${_fold(track.album)}',
            TrackSort.album => _fold(track.album),
            _ => _fold(track.title),
          },
          track: track,
        ),
    ];
    keyed.sort((a, b) {
      final byKey = a.key.compareTo(b.key);
      if (byKey != 0) return byKey;
      final disc = (a.track.discNumber ?? 0).compareTo(b.track.discNumber ?? 0);
      if (disc != 0) return disc;
      final number =
          (a.track.trackNumber ?? 0).compareTo(b.track.trackNumber ?? 0);
      return number != 0
          ? number
          : _fold(a.track.title).compareTo(_fold(b.track.title));
    });
    return [for (final item in keyed) item.track];
  }

  static const _accents = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'å': 'a', //
    'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
    'î': 'i', 'ï': 'i', 'í': 'i', 'ì': 'i', 'ñ': 'n', //
    'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o', 'õ': 'o', 'ø': 'o', //
    'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae',
  };

  /// Accent- and case-insensitive containment, as the library search uses.
  static bool matchesQuery(String value, String query) =>
      _fold(value).contains(_fold(query));

  /// Accent- and case-insensitive key, for ordering names.
  static String sortKey(String value) => _fold(value);

  static String _fold(String value) {
    final lower = value.trim().toLowerCase();
    final buffer = StringBuffer();
    for (final rune in lower.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_accents[char] ?? char);
    }
    return buffer.toString();
  }

  Future<void> setSort(TrackSort value) async {
    if (sort == value) return;
    sort = value;
    notifyListeners();
    await _service.saveSort(value.name);
  }

  Map<String, MusicTrack> get _byId =>
      _byIdCache ??= {for (final track in _tracks) track.id: track};

  /// Every mutation ends with a notification, so derived views are rebuilt
  /// lazily on the next read instead of on every getter call.
  void _invalidateViews() {
    _allTracksCache = null;
    _tracksCache = null;
    _historyCache = null;
    _audiobooksCache = null;
    _audiobookGroupsCache = null;
    _byIdCache = null;
    _bySourceUriCache = null;
  }

  @override
  void notifyListeners() {
    _invalidateViews();
    super.notifyListeners();
  }

  Future<void> load() async {
    final playlists = await _playlistService.load();
    final savedSort = await _service.loadSort();
    _recentSearches = await _service.loadRecentSearches();
    sort = TrackSort.values
            .where((value) => value.name == savedSort)
            .firstOrNull ??
        TrackSort.title;
    _tracks
      ..clear()
      ..addAll(await _service.load());
    _playlists
      ..clear()
      ..addAll(playlists);
    deviceMediaEnabled = await _service.loadDeviceMediaEnabled();
    _hiddenDeviceUris = await _service.loadHiddenDeviceUris();
    _sourceAliases = await _service.loadSourceAliases();
    await _journal.load();
    _refreshDownloadedSourceUris();
    notifyListeners();
  }

  /// Turning the device source off only forgets its tracks: their files
  /// belong to the phone and stay where they are.
  Future<void> setDeviceMediaEnabled(bool enabled) async {
    if (isImporting || isDeleting) return;
    deviceMediaEnabled = enabled;
    await _service.saveDeviceMediaEnabled(enabled);
    if (!enabled) {
      await _forgetTracks({
        for (final track in _tracks)
          if (track.source == MusicSource.deviceMedia) track.id,
      });
    }
    notifyListeners();
  }

  /// Adds audio files found in shared storage and forgets those that
  /// disappeared. Files matching a private track (same title and artist,
  /// durations within two seconds) are skipped to avoid obvious duplicates.
  Future<DeviceScanSummary?> scanDeviceMedia() async {
    if (!deviceMediaEnabled || isImporting || isDeleting) return null;
    isImporting = true;
    notifyListeners();
    try {
      final files = await _deviceMedia.listAudioFiles();
      final known = {
        for (final track in _tracks)
          if (track.source == MusicSource.deviceMedia) track.uri: track,
      };
      final found = {for (final file in files) file.uri.toString()};
      final fresh = files.where((file) {
        final uri = file.uri.toString();
        return !known.containsKey(uri) && !_hiddenDeviceUris.contains(uri);
      });
      final private = <String, List<int?>>{};
      for (final track in _tracks) {
        if (track.source == MusicSource.deviceMedia) continue;
        private.putIfAbsent(_duplicateKey(track), () => []).add(
              track.durationMs,
            );
      }
      bool duplicate(MusicTrack track) =>
          private[_duplicateKey(track)]?.any((duration) =>
              duration == null ||
              track.durationMs == null ||
              (duration - track.durationMs!).abs() <= 2000) ??
          false;

      var added = 0;
      var skipped = 0;
      final pending = fresh.toList();
      importProgress = (completed: 0, total: pending.length);
      notifyListeners();
      for (var index = 0; index < pending.length; index++) {
        try {
          final track = await _service.readDeviceTrack(pending[index]);
          if (duplicate(track)) {
            // Reading the tags already saved its artwork.
            await _service.deletePrivateExtras(track);
            skipped++;
          } else {
            added += _addNewTracks([track]);
          }
        } catch (error) {
          skipped++;
          debugPrint('Device media read failed: ${error.runtimeType}');
        }
        importProgress = (completed: index + 1, total: pending.length);
        notifyListeners();
        // Tag parsing is synchronous; let frames through between files.
        await Future<void>.delayed(Duration.zero);
      }
      // An empty listing more likely means lost access than a wiped phone,
      // so it never removes tracks.
      final missing = files.isEmpty
          ? <String>{}
          : {
              for (final entry in known.entries)
                if (!found.contains(entry.key)) entry.value.id,
              // A copy imported or downloaded after this file was listed
              // shadows it. Favorites and playlist entries keep theirs.
              for (final track in known.values)
                if (duplicate(track) &&
                    !track.favorite &&
                    !_playlists.any(
                        (playlist) => playlist.trackIds.contains(track.id)))
                  track.id,
            };
      if (files.isNotEmpty && !_hiddenDeviceUris.every(found.contains)) {
        _hiddenDeviceUris = _hiddenDeviceUris.where(found.contains).toSet();
        await _service.saveHiddenDeviceUris(_hiddenDeviceUris);
      }
      // The kept copy inherits where listening stopped on the shadowed one.
      for (final track in known.values) {
        if (!missing.contains(track.id) || !found.contains(track.uri)) continue;
        if (track.lastPlayedAt == null && track.lastPositionMs == 0) continue;
        final twin = _tracks.indexWhere((item) =>
            item.source != MusicSource.deviceMedia &&
            _duplicateKey(item) == _duplicateKey(track));
        if (twin == -1) continue;
        final kept = _tracks[twin];
        final newer = kept.lastPlayedAt == null ||
            (track.lastPlayedAt?.isAfter(kept.lastPlayedAt!) ?? false);
        _tracks[twin] = kept.copyWith(
          lastPositionMs: newer ? track.lastPositionMs : kept.lastPositionMs,
          lastPlayedAt: newer ? track.lastPlayedAt : kept.lastPlayedAt,
          playCount: kept.playCount + track.playCount,
        );
        // Positions are also stored on their own and folded back on load.
        if (newer) {
          await _service.savePosition(kept.id, track.lastPositionMs);
        }
      }
      if (missing.isNotEmpty) {
        await _forgetTracks(missing);
      } else if (added > 0) {
        await _service.save(_tracks);
      }
      return (added: added, removed: missing.length, skipped: skipped);
    } finally {
      isImporting = false;
      importProgress = null;
      notifyListeners();
    }
  }

  static String _duplicateKey(MusicTrack track) =>
      '${track.title.trim().toLowerCase()}|${track.artist.trim().toLowerCase()}';

  /// Removes tracks from the index and playlists, with the artwork and
  /// lyrics the app cached for them, without touching their audio files.
  Future<void> _forgetTracks(Set<String> ids) async {
    if (ids.isEmpty) return;
    for (final track in _tracks.where((track) => ids.contains(track.id))) {
      try {
        await _service.deletePrivateExtras(track);
      } on FileSystemException {
        // Left for the orphan cleanup.
      }
    }
    _tracks.removeWhere((track) => ids.contains(track.id));
    _byIdCache = null;
    _allTracksCache = null;
    _tracksCache = null;
    _historyCache = null;
    _bySourceUriCache = null;
    await _service.save(_tracks);
    var playlistsChanged = false;
    for (var index = 0; index < _playlists.length; index++) {
      final playlist = _playlists[index];
      if (playlist.trackIds.any(ids.contains)) {
        _playlists[index] = playlist.copyWith(
          trackIds: playlist.trackIds.where((id) => !ids.contains(id)).toList(),
          updatedAt: _journal.nextTimestamp(),
        );
        playlistsChanged = true;
      }
    }
    if (playlistsChanged) {
      await _playlistService.save(_playlists);
      await _journal.save();
    }
  }

  /// Runs before downloads resume so no import is moving files meanwhile.
  Future<void> removeOrphanFiles() async {
    if (isImporting || isDeleting) return;
    isDeleting = true;
    try {
      final removed = await _service.removeOrphanFiles(_tracks);
      if (removed > 0) debugPrint('Removed $removed orphan library files');
    } catch (error) {
      debugPrint('Orphan cleanup failed: ${error.runtimeType}');
    } finally {
      isDeleting = false;
      notifyListeners();
    }
  }

  void _refreshDownloadedSourceUris() {
    final byId = _byId;
    _downloadedSourceUris = Set.unmodifiable({
      ..._tracks
          .where((track) => track.source == MusicSource.serverDownload)
          .map((track) => track.sourceUri)
          .nonNulls,
      for (final alias in _sourceAliases.entries)
        if (byId.containsKey(alias.value)) alias.key,
    });
  }

  /// Remembers that the file at [sourceUri] is the known track [id], so a
  /// second copy of the same content still counts as downloaded.
  Future<void> _rememberSourceAlias(String? sourceUri, String id) async {
    if (sourceUri == null || _downloadedSourceUris.contains(sourceUri)) return;
    _sourceAliases[sourceUri] = id;
    final byId = _byId;
    _sourceAliases.removeWhere((_, trackId) => !byId.containsKey(trackId));
    _refreshDownloadedSourceUris();
    await _service.saveSourceAliases(_sourceAliases);
    notifyListeners();
  }

  /// On a computer the library follows the servers: a track without a copy
  /// here streams, and giving up a copy keeps the track.
  bool streamsFromServers = false;

  /// Makes the library reflect [files], everything the server at [root]
  /// holds: tracks whose copy is gone stream from it, unknown files join as
  /// streams, and streams it no longer has leave.
  Future<void> adoptServerFiles(Uri root, List<RemoteAudioEntry> files) async {
    // An empty answer more likely means trouble than an emptied server.
    if (files.isEmpty) return;
    final missing = await _service.missingFiles(List.of(_tracks));
    final byUri = {for (final file in files) file.uri.toString(): file};
    final known = <String>{
      ..._sourceAliases.keys,
      for (final track in _tracks)
        if (track.sourceUri != null) track.sourceUri!,
    };
    final matched = await compute(
      (input) => matchServerFiles(input.$1, input.$2),
      (
        [
          for (final track in _tracks)
            if (track.sourceUri == null &&
                track.source != MusicSource.deviceMedia)
              track,
        ],
        [
          for (final file in files)
            if (!known.contains(file.uri.toString())) file,
        ],
      ),
    );
    // The library may have changed meanwhile: everything below is applied at
    // once, to its state of now.
    var changed = false;
    for (var index = 0; index < _tracks.length; index++) {
      final track = _tracks[index];
      final source = track.sourceUri ?? matched[track.id]?.uri.toString();
      if (source == null || !byUri.containsKey(source) || track.isStream) {
        continue;
      }
      final gone = missing.contains(track.id);
      if (!gone && track.sourceUri != null) continue;
      _tracks[index] = track.copyWith(
        uri: gone ? source : null,
        source: gone ? MusicSource.serverStream : null,
        sourceUri: source,
      );
      changed = true;
    }
    final present = <String>{
      ..._sourceAliases.keys,
      for (final track in _tracks)
        if (track.sourceUri != null) track.sourceUri!,
    };
    final now = DateTime.now().toUtc();
    for (final file in files) {
      if (!present.add(file.uri.toString())) continue;
      _tracks.add(trackFromServerFile(file, now));
      changed = true;
    }
    final prefix = root.toString();
    final left = {
      for (final track in _tracks)
        if (track.isStream &&
            track.uri.startsWith(prefix) &&
            !byUri.containsKey(track.uri))
          track.id,
    };
    // A whole part missing means a disk or drive gone from the server, not
    // a tidy-up: favourites and playlists must survive it.
    final streams = _tracks
        .where((track) => track.isStream && track.uri.startsWith(prefix))
        .length;
    if (left.length > 20 && left.length * 5 > streams) left.clear();
    if (left.isNotEmpty) await _forgetTracks(left);
    if (!changed && left.isEmpty) return;
    _invalidateViews();
    _refreshDownloadedSourceUris();
    await _service.save(_tracks);
    notifyListeners();
  }

  /// Completes streamed tracks with the tags read from their server.
  Future<void> describeStreams(Map<String, AudioMetadata> tags) async {
    for (final entry in tags.entries) {
      final track = _byId[entry.key];
      if (track == null || !track.isStream) continue;
      final described = await _service.describe(track, entry.value);
      final index = _tracks.indexWhere((item) => item.id == entry.key);
      if (index == -1 || !_tracks[index].isStream) continue;
      final now = _tracks[index];
      // Played or liked while its tags were being read.
      _tracks[index] = described.copyWith(
        favorite: now.favorite,
        lastPositionMs: now.lastPositionMs,
        lastPlayedAt: now.lastPlayedAt,
        playCount: now.playCount,
      );
    }
    await _service.save(_tracks);
    notifyListeners();
  }

  /// Deletes the copies of [ids] kept here; the tracks go on streaming.
  Future<int> releaseDownloads(Iterable<String> ids) async {
    var released = 0;
    for (final id in ids.toSet()) {
      final track = _byId[id];
      if (track == null || !track.isReleasable) continue;
      await _service.deleteAudio(track);
      final index = _tracks.indexWhere((item) => item.id == id);
      if (index == -1) continue;
      _tracks[index] = _streamOf(_tracks[index]);
      released++;
    }
    if (released == 0) return 0;
    _sourceAliases.removeWhere((_, id) => ids.contains(id));
    _invalidateViews();
    _refreshDownloadedSourceUris();
    await _service.saveSourceAliases(_sourceAliases);
    await _service.save(_tracks);
    notifyListeners();
    return released;
  }

  static MusicTrack _streamOf(MusicTrack track) => track.copyWith(
        uri: track.sourceUri,
        source: MusicSource.serverStream,
      );

  /// Gives the streamed track of the same file the copy just downloaded.
  bool _adoptDownload(MusicTrack copy) {
    final index = _tracks.indexWhere((track) =>
        track.isStream &&
        (track.sourceUri == copy.sourceUri || track.id == copy.id));
    if (index == -1) return false;
    _tracks[index] = _tracks[index].copyWith(
      uri: copy.uri,
      source: MusicSource.serverDownload,
      sourceUri: copy.sourceUri,
    );
    return true;
  }

  bool? isFavorite(String id) => _byId[id]?.favorite;

  /// The imported copy of a server file, used to play it offline.
  MusicTrack? trackForSourceUri(String sourceUri) => (_bySourceUriCache ??= {
        for (final alias in _sourceAliases.entries)
          if (_byId[alias.value] case final track?) alias.key: track,
        for (final track in _tracks)
          if (track.sourceUri != null) track.sourceUri!: track,
      })[sourceUri];

  /// Resolves ids in the given order, skipping tracks that no longer exist.
  List<MusicTrack> tracksByIds(Iterable<String> ids) {
    final byId = _byId;
    return ids.map((id) => byId[id]).nonNulls.where(isShown).toList();
  }

  List<MusicTrack> tracksForPlaylist(MusicPlaylist playlist) {
    final byId = _byId;
    return playlist.trackIds
        .map((id) => byId[id])
        .nonNulls
        .where(isShown)
        .toList();
  }

  Future<MusicPlaylist?> createPlaylist(String name) async {
    final normalized = name.trim();
    if (normalized.isEmpty) return null;
    final now = _journal.nextTimestamp();
    final playlist = MusicPlaylist(
      id: const Uuid().v4(),
      name: normalized,
      trackIds: const [],
      createdAt: now,
      updatedAt: now,
    );
    _playlists.add(playlist);
    await _playlistService.save(_playlists);
    await _journal.save();
    notifyListeners();
    return playlist;
  }

  Future<void> renamePlaylist(String id, String name) async {
    final normalized = name.trim();
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index == -1 || normalized.isEmpty) return;
    _playlists[index] = _playlists[index].copyWith(
      name: normalized,
      updatedAt: _journal.nextTimestamp(),
    );
    await _playlistService.save(_playlists);
    await _journal.save();
    notifyListeners();
  }

  Future<void> updatePlaylistDetails(
    String id, {
    required String name,
    required String description,
  }) async {
    final normalized = name.trim();
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index == -1 || normalized.isEmpty) return;
    _playlists[index] = _playlists[index].copyWith(
      name: normalized,
      description: description.trim(),
      updatedAt: _journal.nextTimestamp(),
    );
    await _playlistService.save(_playlists);
    await _journal.save();
    notifyListeners();
  }

  /// Moves a track using indexes of [tracksForPlaylist].
  Future<void> movePlaylistTrack(
    String playlistId,
    int oldIndex,
    int newIndex,
  ) async {
    final index =
        _playlists.indexWhere((playlist) => playlist.id == playlistId);
    if (index == -1) return;
    final ids =
        tracksForPlaylist(_playlists[index]).map((track) => track.id).toList();
    // References to tracks this device lacks (synced from another phone)
    // stay at the end instead of being dropped.
    final visible = ids.toSet();
    final absent = _playlists[index]
        .trackIds
        .where((id) => !visible.contains(id))
        .toList();
    if (oldIndex < 0 ||
        oldIndex >= ids.length ||
        newIndex < 0 ||
        newIndex >= ids.length ||
        oldIndex == newIndex) {
      return;
    }
    ids.insert(newIndex, ids.removeAt(oldIndex));
    _playlists[index] = _playlists[index].copyWith(
      trackIds: [...ids, ...absent],
      updatedAt: _journal.nextTimestamp(),
    );
    notifyListeners();
    await _playlistService.save(_playlists);
    await _journal.save();
  }

  Future<void> deletePlaylist(String id) async {
    _playlists.removeWhere((playlist) => playlist.id == id);
    _journal.deletedPlaylists[id] = _journal.nextTimestamp();
    await _journal.save();
    await _playlistService.save(_playlists);
    notifyListeners();
  }

  Future<void> addTrackToPlaylist(String playlistId, String trackId) async {
    final index =
        _playlists.indexWhere((playlist) => playlist.id == playlistId);
    if (index == -1 || _playlists[index].trackIds.contains(trackId)) return;
    _playlists[index] = _playlists[index].copyWith(
      trackIds: [..._playlists[index].trackIds, trackId],
      updatedAt: _journal.nextTimestamp(),
    );
    await _playlistService.save(_playlists);
    await _journal.save();
    notifyListeners();
  }

  /// Adds every track missing from the playlist in one save, keeping order.
  Future<int> addTracksToPlaylist(
    String playlistId,
    Iterable<String> trackIds,
  ) async {
    final index =
        _playlists.indexWhere((playlist) => playlist.id == playlistId);
    if (index == -1) return 0;
    final existing = _playlists[index].trackIds.toSet();
    final missing = trackIds.where(existing.add).toList();
    if (missing.isEmpty) return 0;
    _playlists[index] = _playlists[index].copyWith(
      trackIds: [..._playlists[index].trackIds, ...missing],
      updatedAt: _journal.nextTimestamp(),
    );
    await _playlistService.save(_playlists);
    await _journal.save();
    notifyListeners();
    return missing.length;
  }

  /// Returns the track's former position so the removal can be undone.
  Future<int?> removeTrackFromPlaylist(
    String playlistId,
    String trackId,
  ) async {
    final index =
        _playlists.indexWhere((playlist) => playlist.id == playlistId);
    if (index == -1) return null;
    final position = _playlists[index].trackIds.indexOf(trackId);
    if (position == -1) return null;
    _playlists[index] = _playlists[index].copyWith(
      trackIds: _playlists[index]
          .trackIds
          .where((candidate) => candidate != trackId)
          .toList(),
      updatedAt: _journal.nextTimestamp(),
    );
    // Notify first: a swiped row must leave the list in the same frame.
    notifyListeners();
    await _playlistService.save(_playlists);
    await _journal.save();
    return position;
  }

  /// Puts a removed track back at [position] in the stored order.
  Future<void> restoreTrackToPlaylist(
    String playlistId,
    String trackId,
    int position,
  ) async {
    final index =
        _playlists.indexWhere((playlist) => playlist.id == playlistId);
    if (index == -1 || _playlists[index].trackIds.contains(trackId)) return;
    final ids = [..._playlists[index].trackIds];
    ids.insert(position.clamp(0, ids.length), trackId);
    _playlists[index] = _playlists[index].copyWith(
      trackIds: ids,
      updatedAt: _journal.nextTimestamp(),
    );
    notifyListeners();
    await _playlistService.save(_playlists);
    await _journal.save();
  }

  /// Deletes app-owned tracks with their files. Device media tracks are only
  /// hidden: their files belong to the phone and later scans skip them.
  Future<int> deleteTracks(Iterable<String> ids) async {
    if (isDeleting || isImporting) return 0;
    if (streamsFromServers) {
      final all = ids.toSet();
      final kept = {
        for (final id in all)
          if (_byId[id]?.isReleasable ?? false) id,
      };
      final released = await releaseDownloads(kept);
      // A streamed track has no file to delete, and the next refresh would
      // bring it back.
      ids = all
          .difference(kept)
          .where((id) => _byId[id]?.isStream != true)
          .toList();
      if (ids.isEmpty) return released;
    }
    isDeleting = true;
    notifyListeners();
    final removedIds = <String>{};
    var hiddenChanged = false;
    try {
      for (final id in ids.toSet()) {
        final track = _byId[id];
        if (track == null) continue;
        if (track.source == MusicSource.deviceMedia) {
          try {
            await _service.deletePrivateExtras(track);
          } on FileSystemException {
            // Left for the orphan cleanup.
          }
          hiddenChanged = _hiddenDeviceUris.add(track.uri) || hiddenChanged;
        } else {
          await _service.deleteTrackFiles(track);
        }
        _tracks.removeWhere((candidate) => candidate.id == id);
        _byIdCache?.remove(id);
        removedIds.add(id);
      }
      return removedIds.length;
    } finally {
      try {
        if (hiddenChanged) {
          await _service.saveHiddenDeviceUris(_hiddenDeviceUris);
        }
        if (removedIds.isNotEmpty) {
          _refreshDownloadedSourceUris();
          await _service.save(_tracks);
          for (var index = 0; index < _playlists.length; index++) {
            final playlist = _playlists[index];
            if (playlist.trackIds.any(removedIds.contains)) {
              _playlists[index] = playlist.copyWith(
                trackIds: playlist.trackIds
                    .where((id) => !removedIds.contains(id))
                    .toList(),
                updatedAt: _journal.nextTimestamp(),
              );
            }
          }
          await _playlistService.save(_playlists);
          await _journal.save();
        }
      } finally {
        isDeleting = false;
        notifyListeners();
      }
    }
  }

  /// Latest searches first, used as suggestions when the field is empty.
  List<String> get recentSearches => List.unmodifiable(_recentSearches);

  /// Playlists whose name or description matches the search, ignoring
  /// case and accents.
  List<MusicPlaylist> get matchingPlaylists {
    final needle = _fold(query);
    if (needle.isEmpty) return playlists;
    return _playlists
        .where((playlist) =>
            _fold(playlist.name).contains(needle) ||
            _fold(playlist.description).contains(needle))
        .toList();
  }

  Future<void> rememberSearch(String value) async {
    final search = value.trim();
    if (search.length < 2) return;
    final folded = _fold(search);
    _recentSearches = [
      search,
      ..._recentSearches.where((item) => _fold(item) != folded),
    ].take(8).toList();
    notifyListeners();
    await _service.saveRecentSearches(_recentSearches);
  }

  Future<void> clearRecentSearches() async {
    _recentSearches = const [];
    notifyListeners();
    await _service.saveRecentSearches(const []);
  }

  void setQuery(String value) {
    query = value;
    notifyListeners();
  }

  void toggleFavoritesFilter() {
    favoritesOnly = !favoritesOnly;
    notifyListeners();
  }

  /// Progress of the running local import, or `null` when none is running.
  ({int completed, int total})? importProgress;

  Future<LocalImportSummary?> importFiles() =>
      _importLocal(_service.pickAndImport);

  Future<LocalImportSummary?> importDirectory({String? dialogTitle}) =>
      _importLocal(({onProgress}) => _service.pickDirectoryAndImport(
            onProgress: onProgress,
            dialogTitle: dialogTitle,
          ));

  Future<LocalImportSummary?> _importLocal(
    Future<LocalImportResult?> Function({ImportProgressCallback? onProgress})
        pick,
  ) async {
    if (isImporting || isDeleting) return null;
    isImporting = true;
    notifyListeners();
    try {
      final result = await pick(onProgress: (completed, total) {
        importProgress = (completed: completed, total: total);
        notifyListeners();
      });
      if (result == null) return null;
      final added = _addNewTracks(result.tracks);
      if (added > 0) await _service.save(_tracks);
      return (
        added: added,
        skipped: result.tracks.length - added,
        failed: result.failed,
      );
    } finally {
      isImporting = false;
      importProgress = null;
      notifyListeners();
    }
  }

  int _addNewTracks(Iterable<MusicTrack> incoming) {
    final byId = _byId;
    var added = 0;
    for (final track in incoming) {
      if (byId.containsKey(track.id)) continue;
      _tracks.add(track);
      byId[track.id] = track;
      added++;
    }
    if (added > 0) {
      _allTracksCache = null;
      _tracksCache = null;
      _historyCache = null;
      _bySourceUriCache = null;
    }
    return added;
  }

  Future<void> toggleFavorite(String id) async {
    final index = _tracks.indexWhere((track) => track.id == id);
    if (index == -1) return;
    _tracks[index] =
        _tracks[index].copyWith(favorite: !_tracks[index].favorite);
    _journal.favoriteTimes[id] = _journal.nextTimestamp();
    await _service.save(_tracks);
    await _journal.save();
    notifyListeners();
  }

  /// State shared with other devices. Device media tracks are left out:
  /// their path-based ids mean nothing on another phone.
  SyncPayload syncSnapshot() => SyncPayload(
        tracks: {
          for (final track in _tracks)
            if (track.source != MusicSource.deviceMedia &&
                (track.favorite ||
                    track.playCount > 0 ||
                    _journal.positionTimes.containsKey(track.id) ||
                    _journal.favoriteTimes.containsKey(track.id)))
              track.id: SyncTrackState(
                favorite: track.favorite,
                favoriteAt: _journal.favoriteTimes[track.id],
                playCount: track.playCount,
                playCountsByDevice: _journal.playCounts[track.id] ??
                    (track.playCount == 0
                        ? const {}
                        : {'legacy': track.playCount}),
                lastPlayedAt: track.lastPlayedAt,
                positionMs: _journal.positionTimes.containsKey(track.id)
                    ? track.lastPositionMs
                    : null,
                positionAt: _journal.positionTimes[track.id],
              ),
        },
        playlists: List.of(_playlists),
        deletedPlaylists: Map.of(_journal.deletedPlaylists),
      );

  /// Adopts a merged sync state. Entries for tracks missing here are kept
  /// in the shared file by the caller, not applied.
  Future<void> applySync(SyncPayload merged) async {
    var tracksChanged = false;
    for (var index = 0; index < _tracks.length; index++) {
      final track = _tracks[index];
      final state = merged.tracks[track.id];
      if (state == null || track.source == MusicSource.deviceMedia) continue;
      final playCount =
          state.playCount > track.playCount ? state.playCount : track.playCount;
      final lastPlayedAt = switch ((track.lastPlayedAt, state.lastPlayedAt)) {
        (final local?, final remote?) => remote.isAfter(local) ? remote : local,
        (final local, final remote) => local ?? remote,
      };
      if (state.favorite != track.favorite ||
          playCount != track.playCount ||
          lastPlayedAt != track.lastPlayedAt) {
        _tracks[index] = track.copyWith(
          favorite: state.favorite,
          playCount: playCount,
          lastPlayedAt: lastPlayedAt,
        );
        tracksChanged = true;
      }
      if (state.favoriteAt != null) {
        _journal.favoriteTimes[track.id] = state.favoriteAt!;
        _journal.observe(state.favoriteAt!);
      }
      if (state.positionAt != null) {
        // Observing a bookmark is not accepting it. Keep the local timestamp
        // paired with the local position until the user chooses to resume.
        _journal.observe(state.positionAt!);
      }
      if (state.lastPlayedAt != null) _journal.observe(state.lastPlayedAt!);
      if (state.playCountsByDevice.isNotEmpty) {
        final counters = Map<String, int>.of(state.playCountsByDevice);
        final legacyRemainder = state.playCount -
            counters.values.fold<int>(0, (sum, value) => sum + value);
        if (legacyRemainder > 0) counters['legacy'] = legacyRemainder;
        _journal.playCounts[track.id] = counters;
      }
    }
    for (final playlist in merged.playlists) {
      _journal.observe(playlist.updatedAt);
    }
    for (final at in merged.deletedPlaylists.values) {
      _journal.observe(at);
    }
    _playlists
      ..clear()
      ..addAll(merged.playlists);
    _journal.deletedPlaylists
      ..clear()
      ..addAll(merged.deletedPlaylists);
    if (tracksChanged) {
      _invalidateViews();
      await _service.save(_tracks);
    }
    await _playlistService.save(_playlists);
    await _journal.save();
    notifyListeners();
  }

  Future<bool> importRemote({
    required String name,
    required Uri uri,
    Map<String, String> headers = const {},
  }) async {
    isImporting = true;
    notifyListeners();
    try {
      final track = await _service.importRemote(
        name: name,
        uri: uri,
        headers: headers,
      );
      if (_addNewTracks([track]) == 0) {
        await _rememberSourceAlias(track.sourceUri, track.id);
        return false;
      }
      _refreshDownloadedSourceUris();
      await _service.save(_tracks);
      return true;
    } finally {
      isImporting = false;
      notifyListeners();
    }
  }

  Future<({int added, int skipped, int failed})> importRemoteFiles({
    required List<RemoteAudioEntry> files,
    Map<String, String> headers = const {},
    void Function(int completed, int total)? onProgress,
  }) async {
    var added = 0;
    var skipped = 0;
    var failed = 0;
    isImporting = true;
    notifyListeners();
    try {
      for (var index = 0; index < files.length; index++) {
        final file = files[index];
        try {
          final track = await _service.importRemote(
            name: file.name,
            uri: file.uri,
            headers: headers,
          );
          if (_addNewTracks([track]) == 0) {
            await _rememberSourceAlias(track.sourceUri, track.id);
            skipped++;
          } else {
            added++;
          }
        } catch (_) {
          failed++;
        }
        onProgress?.call(index + 1, files.length);
      }
      if (added > 0) await _service.save(_tracks);
      if (added > 0) _refreshDownloadedSourceUris();
      return (added: added, skipped: skipped, failed: failed);
    } finally {
      isImporting = false;
      notifyListeners();
    }
  }

  Future<bool> importDownloadedFile({
    required String sourcePath,
    required String originalName,
    String? sourceUri,
  }) async {
    final track = await _service.importDownloadedFile(
      sourcePath: sourcePath,
      originalName: originalName,
      sourceUri: sourceUri,
    );
    if (_adoptDownload(track)) {
      _invalidateViews();
      _refreshDownloadedSourceUris();
      await _service.save(_tracks);
      notifyListeners();
      return true;
    }
    if (_addNewTracks([track]) == 0) {
      await _rememberSourceAlias(track.sourceUri, track.id);
      return false;
    }
    _refreshDownloadedSourceUris();
    await _service.save(_tracks);
    notifyListeners();
    return true;
  }

  Future<void> savePosition(String id, Duration position) async {
    final index = _tracks.indexWhere((track) => track.id == id);
    if (index == -1) return;
    _tracks[index] =
        _tracks[index].copyWith(lastPositionMs: position.inMilliseconds);
    _invalidateViews();
    if (_tracks[index].isAudiobook) {
      _journal.positionTimes[id] = _journal.nextTimestamp();
      await _journal.save();
    }
    await _service.savePosition(id, position.inMilliseconds);
  }

  /// When this device last saved the resume point of [id], if it ever did.
  DateTime? positionTime(String id) => _journal.positionTimes[id];

  /// Adopts a resume point chosen from another device.
  Future<void> adoptSyncedPosition(
      String id, int positionMs, DateTime at) async {
    final index = _tracks.indexWhere((track) => track.id == id);
    if (index == -1) return;
    _tracks[index] = _tracks[index].copyWith(lastPositionMs: positionMs);
    _journal.positionTimes[id] = at;
    _journal.observe(at);
    _invalidateViews();
    await _journal.save();
    await _service.savePosition(id, positionMs);
    notifyListeners();
  }

  /// Marks the local resume point as the newest, so the next sync keeps it.
  Future<void> touchPosition(String id) async {
    _journal.positionTimes[id] = _journal.nextTimestamp();
    await _journal.save();
  }

  MusicTrack? trackById(String id) =>
      _tracks.where((track) => track.id == id).firstOrNull;

  Future<void> recordPlayed(String id) async {
    final index = _tracks.indexWhere((track) => track.id == id);
    if (index == -1) return;
    final track = _tracks[index];
    final counters = _journal.playCounts.putIfAbsent(
        id,
        () => {
              if (track.playCount > 0) 'legacy': track.playCount,
            });
    counters.update(_journal.deviceId, (count) => count + 1, ifAbsent: () => 1);
    _tracks[index] = track.copyWith(
      lastPlayedAt: _journal.nextTimestamp(),
      playCount: counters.values.fold<int>(0, (sum, value) => sum + value),
    );
    await _service.save(_tracks);
    await _journal.save();
    notifyListeners();
  }
}
