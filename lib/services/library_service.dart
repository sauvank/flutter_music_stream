import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/music_track.dart';
import 'audio_metadata_service.dart';
import 'lyrics_service.dart';

typedef ImportProgressCallback = void Function(int completed, int total);
typedef LocalImportResult = ({List<MusicTrack> tracks, int failed});

class LibraryService {
  LibraryService(
      {AudioMetadataService? metadataService,
      LyricsService? lyricsService,
      Future<Directory> Function()? documentsDirectory})
      : _metadataService = metadataService ?? const AudioMetadataService(),
        _lyricsService = lyricsService ?? LyricsService.shared,
        _documentsDirectory =
            documentsDirectory ?? getApplicationDocumentsDirectory;

  static const _libraryKey = 'music_library_v1';
  static const _positionsKey = 'music_positions_v1';
  static const _sortKey = 'library_sort_v1';
  static const _recentSearchesKey = 'recent_searches_v1';
  static const _deviceMediaKey = 'device_media_enabled_v1';
  static const _hiddenDeviceMediaKey = 'device_media_hidden_v1';
  static const _sourceAliasesKey = 'download_source_aliases_v1';
  static const supportedExtensions = <String>[
    'mp3',
    'm4a',
    'm4b',
    'aac',
    'flac',
    'ogg',
    'opus',
    'wav'
  ];
  final AudioMetadataService _metadataService;
  final LyricsService _lyricsService;
  final Future<Directory> Function() _documentsDirectory;
  Future<void> _saveChain = Future.value();
  final Map<String, int> _positions = {};

  Future<void> deleteTrackFiles(MusicTrack track) async {
    final root = await _documentsDirectory();
    final musicDirectory = p.normalize(p.join(root.path, 'music'));
    final audioUri = Uri.parse(track.uri);
    if (audioUri.scheme != 'file' ||
        p.dirname(p.normalize(audioUri.toFilePath())) != musicDirectory) {
      throw StateError(
          'Le morceau ne se trouve pas dans le stockage de l’application.');
    }
    final audio = File.fromUri(audioUri);
    if (await audio.exists()) await audio.delete();
    await deletePrivateExtras(track);
  }

  /// Deletes only the audio copy of a track that stays in the library.
  Future<void> deleteAudio(MusicTrack track) async {
    final root = await _documentsDirectory();
    final uri = Uri.parse(track.uri);
    if (uri.scheme != 'file' ||
        p.dirname(p.normalize(uri.toFilePath())) !=
            p.normalize(p.join(root.path, 'music'))) {
      return;
    }
    final audio = File.fromUri(uri);
    if (await audio.exists()) await audio.delete();
  }

  /// Ids of the tracks whose local file is gone.
  Future<Set<String>> missingFiles(Iterable<MusicTrack> tracks) async {
    final missing = <String>{};
    for (final track in tracks) {
      final uri = Uri.tryParse(track.uri);
      if (uri?.scheme == 'file' && !await File.fromUri(uri!).exists()) {
        missing.add(track.id);
      }
    }
    return missing;
  }

  /// [track] completed with the [tags] read from its server.
  Future<MusicTrack> describe(MusicTrack track, AudioMetadata tags) async =>
      _withTags(track, tags, await _saveArtwork(track.id, tags));

  /// Deletes the artwork copy and cached lyrics the app keeps for a track,
  /// never the audio file itself.
  Future<void> deletePrivateExtras(MusicTrack track) async {
    final root = await _documentsDirectory();
    final artworkUri = Uri.tryParse(track.artworkUri ?? '');
    if (artworkUri?.scheme == 'file' &&
        p.dirname(p.normalize(artworkUri!.toFilePath())) ==
            p.normalize(p.join(root.path, 'artwork'))) {
      final artwork = File.fromUri(artworkUri);
      if (await artwork.exists()) await artwork.delete();
    }
    await _lyricsService.delete(track.id);
  }

  /// Deletes private copies that no track references, such as files copied
  /// by an import or download interrupted before the index was saved.
  ///
  /// Files are matched by name, which derives from the content hash, so a
  /// different documents path prefix cannot make the whole library look
  /// orphaned. Nothing is deleted without tracks, or when orphans outnumber
  /// them, because that points to an unreadable index rather than leftovers.
  Future<int> removeOrphanFiles(List<MusicTrack> tracks) async {
    if (tracks.isEmpty) return 0;
    String? fileName(String? value) {
      final uri = Uri.tryParse(value ?? '');
      return uri?.scheme == 'file' ? p.basename(uri!.toFilePath()) : null;
    }

    final referenced = {
      for (final track in tracks) ...[
        fileName(track.uri),
        fileName(track.artworkUri),
      ],
    }.nonNulls.toSet();
    final root = await _documentsDirectory();
    final orphans = <File>[];
    for (final name in const ['music', 'artwork']) {
      final directory = Directory(p.join(root.path, name));
      if (!await directory.exists()) continue;
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File && !referenced.contains(p.basename(entity.path))) {
          orphans.add(entity);
        }
      }
    }
    if (orphans.length > tracks.length) return 0;
    var removed = 0;
    for (final file in orphans) {
      try {
        await file.delete();
        removed++;
      } on FileSystemException {
        // Retried on the next launch.
      }
    }
    return removed;
  }

  Future<List<MusicTrack>> load() async {
    final preferences = await SharedPreferences.getInstance();
    final serialized = preferences.getString(_libraryKey);
    if (serialized == null || serialized.isEmpty) return [];
    try {
      final tracks = serialized.length > 50000
          ? await compute(MusicTrack.decodeAll, serialized)
          : MusicTrack.decodeAll(serialized);
      _positions
        ..clear()
        ..addAll(_decodePositions(preferences.getString(_positionsKey)));
      if (_positions.isNotEmpty) {
        for (var index = 0; index < tracks.length; index++) {
          final position = _positions[tracks[index].id];
          if (position != null) {
            tracks[index] = tracks[index].copyWith(lastPositionMs: position);
          }
        }
      }
      var changed = false;
      for (var index = 0; index < tracks.length; index++) {
        if (tracks[index].metadataRead || tracks[index].isStream) continue;
        tracks[index] = await _readMetadata(tracks[index]);
        changed = true;
      }
      if (changed) await save(tracks);
      return tracks;
    } on FormatException {
      return [];
    }
  }

  Future<bool> loadDeviceMediaEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_deviceMediaKey) ?? false;

  Future<void> saveDeviceMediaEnabled(bool enabled) async =>
      (await SharedPreferences.getInstance()).setBool(_deviceMediaKey, enabled);

  /// Uris of phone files removed from MusicStream, skipped by later scans.
  Future<Set<String>> loadHiddenDeviceUris() async =>
      ((await SharedPreferences.getInstance())
                  .getStringList(_hiddenDeviceMediaKey) ??
              const <String>[])
          .toSet();

  Future<void> saveHiddenDeviceUris(Set<String> uris) async =>
      (await SharedPreferences.getInstance())
          .setStringList(_hiddenDeviceMediaKey, uris.toList()..sort());

  /// Server files whose content is already in the library under another
  /// source, as url to track id.
  Future<Map<String, String>> loadSourceAliases() async {
    final value =
        (await SharedPreferences.getInstance()).getString(_sourceAliasesKey);
    if (value == null) return {};
    try {
      return (jsonDecode(value) as Map).cast<String, Object?>().map(
          (url, id) => MapEntry(url, id! as String));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveSourceAliases(Map<String, String> aliases) async =>
      (await SharedPreferences.getInstance())
          .setString(_sourceAliasesKey, jsonEncode(aliases));

  /// Builds a track for a file left in shared storage. Its id derives from
  /// the path, since hashing every file's content would make scans slow.
  Future<MusicTrack> readDeviceTrack(File file) => _readMetadata(MusicTrack(
        id: deviceTrackId(file.path),
        title: _titleFromFilename(p.basename(file.path)),
        uri: file.uri.toString(),
        addedAt: DateTime.now().toUtc(),
        source: MusicSource.deviceMedia,
      ));

  static String deviceTrackId(String path) =>
      'device-${sha256.convert(utf8.encode(path))}';

  Future<String?> loadSort() async =>
      (await SharedPreferences.getInstance()).getString(_sortKey);

  Future<void> saveSort(String value) async =>
      (await SharedPreferences.getInstance()).setString(_sortKey, value);

  Future<List<String>> loadRecentSearches() async =>
      (await SharedPreferences.getInstance())
          .getStringList(_recentSearchesKey) ??
      const [];

  Future<void> saveRecentSearches(List<String> values) async =>
      (await SharedPreferences.getInstance())
          .setStringList(_recentSearchesKey, values);

  Future<void> save(List<MusicTrack> tracks) {
    final snapshot = List<MusicTrack>.of(tracks);
    final result = _saveChain.then((_) => _write(snapshot));
    _saveChain = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Persists a playback position without re-encoding the whole library.
  ///
  /// Positions live in a small side table that is folded back into the index
  /// on load and cleared by the next full [save], whose snapshot is newer.
  Future<void> savePosition(String id, int positionMs) {
    final result = _saveChain.then((_) async {
      _positions[id] = positionMs;
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_positionsKey, jsonEncode(_positions));
    });
    _saveChain = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _write(List<MusicTrack> tracks) async {
    final preferences = await SharedPreferences.getInstance();
    final serialized = tracks.length > 100
        ? await compute(MusicTrack.encodeAll, tracks)
        : MusicTrack.encodeAll(tracks);
    await preferences.setString(_libraryKey, serialized);
    if (_positions.isNotEmpty || preferences.containsKey(_positionsKey)) {
      _positions.clear();
      await preferences.remove(_positionsKey);
    }
  }

  static Map<String, int> _decodePositions(String? value) {
    if (value == null || value.isEmpty) return const {};
    try {
      final decoded = jsonDecode(value);
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is int)
            entry.key as String: entry.value as int,
      };
    } on FormatException {
      return const {};
    }
  }

  Future<LocalImportResult?> pickAndImport({
    ImportProgressCallback? onProgress,
  }) async {
    final selection = await FilePicker.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: [...supportedExtensions, 'lrc'],
    );
    if (selection == null) return null;
    final selected = selection.files.where((picked) => picked.path != null);
    final sidecars = {
      for (final picked in selected)
        if (p.extension(picked.name).toLowerCase() == '.lrc')
          p.basenameWithoutExtension(picked.name).toLowerCase():
              File(picked.path!),
    };
    return _importSources(
        selected
            .where((picked) => supportedExtensions.contains(
                p.extension(picked.name).replaceFirst('.', '').toLowerCase()))
            .map((picked) => (
                  path: picked.path!,
                  name: picked.name,
                  sidecar: sidecars[
                      p.basenameWithoutExtension(picked.name).toLowerCase()],
                )),
        onProgress: onProgress);
  }

  Future<LocalImportResult?> pickDirectoryAndImport({
    ImportProgressCallback? onProgress,
    String? dialogTitle,
  }) async {
    final selectedPath = await FilePicker.getDirectoryPath(
      dialogTitle: dialogTitle,
    );
    if (selectedPath == null) return null;
    final directory = Directory(selectedPath);
    if (!await directory.exists()) return null;
    final files = <File>[];
    final sidecars = <String, File>{};
    await for (final entity
        in directory.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final extension =
          p.extension(entity.path).replaceFirst('.', '').toLowerCase();
      if (extension == 'lrc') {
        sidecars[p.withoutExtension(entity.path).toLowerCase()] = entity;
      } else if (supportedExtensions.contains(extension)) {
        files.add(entity);
      }
    }
    final sources = files
        .map((file) => (
              path: file.path,
              name: p.basename(file.path),
              sidecar: sidecars[p.withoutExtension(file.path).toLowerCase()],
            ))
        .toList();
    sources.sort((a, b) => a.path.compareTo(b.path));
    return _importSources(sources, onProgress: onProgress);
  }

  Future<LocalImportResult> _importSources(
    Iterable<({String path, String name, File? sidecar})> sources, {
    ImportProgressCallback? onProgress,
  }) async {
    final items = sources.toList();
    final root = await getApplicationDocumentsDirectory();
    final musicDirectory = Directory(p.join(root.path, 'music'));
    await musicDirectory.create(recursive: true);
    final imported = <MusicTrack>[];
    var failed = 0;
    onProgress?.call(0, items.length);
    for (var index = 0; index < items.length; index++) {
      try {
        imported.add(await _importSource(items[index], musicDirectory));
      } catch (error) {
        // One unreadable file must not abort the rest of the selection.
        failed++;
        debugPrint('Local import failed: ${error.runtimeType}');
      }
      onProgress?.call(index + 1, items.length);
    }
    return (tracks: imported, failed: failed);
  }

  Future<MusicTrack> _importSource(
    ({String path, String name, File? sidecar}) item,
    Directory musicDirectory,
  ) async {
    final source = File(item.path);
    final id = (await sha256.bind(source.openRead()).first).toString();
    final safeName =
        '${id.substring(0, 16)}${p.extension(item.name).toLowerCase()}';
    final destination = File(p.join(musicDirectory.path, safeName));
    if (!await destination.exists()) await source.copy(destination.path);
    if (item.sidecar != null) {
      try {
        await _lyricsService.importSidecar(id, item.sidecar!);
      } on FileSystemException {
        // A missing or unreadable sidecar must not prevent audio import.
      } on FormatException {
        // Invalid lyrics do not prevent audio import.
      }
    }
    return _readMetadata(MusicTrack(
      id: id,
      title: _titleFromFilename(item.name),
      uri: destination.uri.toString(),
      addedAt: DateTime.now().toUtc(),
      source: MusicSource.localImport,
    ));
  }

  Future<MusicTrack> importRemote({
    required String name,
    required Uri uri,
    Map<String, String> headers = const {},
  }) async {
    final root = await getApplicationDocumentsDirectory();
    final musicDirectory = Directory(p.join(root.path, 'music'));
    await musicDirectory.create(recursive: true);
    final temporary = File(p.join(
      musicDirectory.path,
      '.download-${DateTime.now().microsecondsSinceEpoch}',
    ));
    try {
      await Dio().download(
        uri.toString(),
        temporary.path,
        options: Options(headers: headers),
      );
      final id = (await sha256.bind(temporary.openRead()).first).toString();
      final extension = p.extension(name).toLowerCase();
      final destination = File(
        p.join(musicDirectory.path, '${id.substring(0, 16)}$extension'),
      );
      if (await destination.exists()) {
        await temporary.delete();
      } else {
        await temporary.rename(destination.path);
      }
      return _readMetadata(MusicTrack(
        id: id,
        title: _titleFromFilename(name),
        uri: destination.uri.toString(),
        addedAt: DateTime.now().toUtc(),
        source: MusicSource.serverDownload,
        sourceUri: uri.toString(),
      ));
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  Future<MusicTrack> importDownloadedFile({
    required String sourcePath,
    required String originalName,
    String? sourceUri,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException(
          'Le fichier téléchargé est introuvable.', sourcePath);
    }
    final id = (await sha256.bind(source.openRead()).first).toString();
    final root = await getApplicationDocumentsDirectory();
    final musicDirectory = Directory(p.join(root.path, 'music'));
    await musicDirectory.create(recursive: true);
    final extension = p.extension(originalName).toLowerCase();
    final destination = File(
      p.join(musicDirectory.path, '${id.substring(0, 16)}$extension'),
    );
    if (await destination.exists()) {
      await source.delete();
    } else {
      try {
        await source.rename(destination.path);
      } on FileSystemException {
        await source.copy(destination.path);
        await source.delete();
      }
    }
    return _readMetadata(MusicTrack(
      id: id,
      title: _titleFromFilename(originalName),
      uri: destination.uri.toString(),
      addedAt: DateTime.now().toUtc(),
      source: MusicSource.serverDownload,
      sourceUri: sourceUri,
    ));
  }

  String _titleFromFilename(String name) {
    final base = p.basenameWithoutExtension(name).replaceAll('_', ' ');
    return base.trim().isEmpty ? MusicTrack.untitled : base.trim();
  }

  Future<MusicTrack> _readMetadata(MusicTrack track) async {
    try {
      final file = File.fromUri(Uri.parse(track.uri));
      if (!await file.exists()) return _withMetadataRead(track);
      final metadata = await _metadataService.read(file.path);
      return _withTags(track, metadata, await _saveArtwork(track.id, metadata));
    } catch (_) {
      // A malformed or unsupported tag must never prevent importing its audio.
      return _withMetadataRead(track);
    }
  }

  static MusicTrack _withTags(
    MusicTrack track,
    AudioMetadata metadata,
    String? artworkUri,
  ) =>
      MusicTrack(
        id: track.id,
        title: metadata.title ?? track.title,
        artist: metadata.artist ?? track.artist,
        album: metadata.album ?? track.album,
        genre: metadata.genre ?? track.genre,
        artworkUri: artworkUri ?? track.artworkUri,
        trackNumber: metadata.trackNumber ?? track.trackNumber,
        discNumber: metadata.discNumber ?? track.discNumber,
        uri: track.uri,
        durationMs: metadata.durationMs ?? track.durationMs,
        favorite: track.favorite,
        lastPositionMs: track.lastPositionMs,
        lastPlayedAt: track.lastPlayedAt,
        playCount: track.playCount,
        metadataRead: true,
        source: track.source,
        sourceUri: track.sourceUri,
        addedAt: track.addedAt,
        chapters: metadata.chapters,
      );

  Future<String?> _saveArtwork(String trackId, AudioMetadata metadata) async {
    final bytes = metadata.artworkBytes;
    if (bytes == null || bytes.isEmpty) return null;
    final root = await getApplicationDocumentsDirectory();
    final artworkDirectory = Directory(p.join(root.path, 'artwork'));
    await artworkDirectory.create(recursive: true);
    final artwork = File(p.join(
      artworkDirectory.path,
      // A streamed track is known by its address, which no file can be named.
      '${trackId.contains(':') ? sha256.convert(utf8.encode(trackId)) : trackId}'
          '.${metadata.artworkExtension ?? 'jpg'}',
    ));
    await artwork.writeAsBytes(bytes, flush: true);
    return artwork.uri.toString();
  }

  MusicTrack _withMetadataRead(MusicTrack track) => MusicTrack(
        id: track.id,
        title: track.title,
        artist: track.artist,
        album: track.album,
        genre: track.genre,
        artworkUri: track.artworkUri,
        trackNumber: track.trackNumber,
        discNumber: track.discNumber,
        uri: track.uri,
        durationMs: track.durationMs,
        favorite: track.favorite,
        lastPositionMs: track.lastPositionMs,
        lastPlayedAt: track.lastPlayedAt,
        playCount: track.playCount,
        metadataRead: true,
        source: track.source,
        sourceUri: track.sourceUri,
        addedAt: track.addedAt,
        chapters: track.chapters,
      );
}
