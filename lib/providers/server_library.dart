import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/music_track.dart';
import '../models/remote_audio_entry.dart';
import '../models/server_profile.dart';
import '../services/audio_metadata_service.dart';
import '../services/remote_audio_metadata_service.dart';
import 'library_provider.dart';
import 'server_provider.dart';

/// Keeps the library of a computer in step with its servers, so everything
/// they hold can be browsed and streamed without being downloaded.
///
/// FTP is left out: the players cannot stream it.
class ServerLibrary extends ChangeNotifier {
  ServerLibrary(
    this._library,
    this._servers, {
    RemoteAudioMetadataService? metadata,
  }) : _metadata = metadata ??
            // The tags and cover sit at the start; the usual sample would
            // read gigabytes over a whole server.
            RemoteAudioMetadataService(sampleLimit: 2 * 1024 * 1024);

  final LibraryProvider _library;
  final ServerProvider _servers;
  final RemoteAudioMetadataService _metadata;
  Set<String> _seen = const {};
  Future<bool>? _running;
  bool _describing = false;
  bool _disposed = false;

  bool get refreshing => _running != null;

  /// Refreshes now, then whenever a server is added or removed.
  void start() {
    _servers.addListener(_onServers);
    _onServers();
  }

  void _onServers() {
    _library.setStreamRoots([
      for (final profile in _servers.profiles)
        if (profile.type != ServerType.ftp) _servers.rootOf(profile),
    ]);
    final ids = {for (final profile in _servers.profiles) profile.id};
    if (setEquals(ids, _seen)) return;
    _seen = ids;
    // The profile is announced before its password is stored.
    unawaited(Future<void>.delayed(const Duration(milliseconds: 500), refresh));
  }

  /// False when a server could not be read; what it holds is then kept.
  Future<bool> refresh() {
    final running = _running;
    if (running != null || _disposed) return running ?? Future.value(false);
    final refresh = _refresh().whenComplete(() {
      _running = null;
      if (!_disposed) notifyListeners();
    });
    _running = refresh;
    notifyListeners();
    return refresh;
  }

  Future<bool> _refresh() async {
    var complete = true;
    try {
      await _servers.loadCredentials();
    } catch (error) {
      debugPrint('Server credentials unreadable: ${error.runtimeType}');
      return false;
    }
    for (final profile in _servers.profiles.toList()) {
      if (profile.type == ServerType.ftp) continue;
      try {
        final files = await _servers.allFiles(profile);
        await _library.adoptServerFiles(_servers.rootOf(profile), files);
      } catch (error) {
        complete = false;
        debugPrint('Server refresh failed: ${error.runtimeType}');
      }
    }
    unawaited(_describe());
    return complete;
  }

  /// Reads the tags of streams known only by their path, folder by folder:
  /// an album changes name at once instead of splitting for a while.
  Future<void> _describe() async {
    if (_describing) return;
    _describing = true;
    try {
      final folders = <String, List<MusicTrack>>{};
      for (final track in _library.allTracks) {
        if (!track.isStream || track.metadataRead) continue;
        final folder = track.uri.substring(0, track.uri.lastIndexOf('/'));
        folders.putIfAbsent(folder, () => []).add(track);
      }
      var failures = 0;
      // In any order, so folders without tags never hold back the others.
      for (final tracks in folders.values.toList()..shuffle()) {
        final tags = <String, AudioMetadata>{};
        // One at a time: home servers refuse much more, and playing comes
        // first.
        for (final track in tracks) {
          final read = await _tagsOf(track);
          if (_disposed) return;
          if (read != null) tags[track.id] = read;
        }
        if (tags.isEmpty) {
          // Likely out of reach rather than untagged; the next refresh
          // tries again.
          if (++failures == 3) return;
          continue;
        }
        failures = 0;
        await _library.describeStreams(tags);
      }
    } catch (error) {
      debugPrint('Server tags unavailable: ${error.runtimeType}');
    } finally {
      _describing = false;
    }
  }

  Future<AudioMetadata?> _tagsOf(MusicTrack track) async {
    final uri = Uri.parse(track.uri);
    final result = await _metadata.load(
      remoteEntryOf(track),
      headers: _servers.headersFor(uri),
    );
    final artwork = result.artworkPath;
    if (artwork != null) {
      // The library keeps its own copy.
      unawaited(File(artwork).delete().then((_) {}, onError: (_) {}));
    }
    return result.tags;
  }

  @override
  void dispose() {
    _disposed = true;
    _servers.removeListener(_onServers);
    super.dispose();
  }
}

/// The server file behind a streamed [track].
RemoteAudioEntry remoteEntryOf(MusicTrack track) {
  final uri = Uri.parse(track.sourceUri ?? track.uri);
  return RemoteAudioEntry(
    name: uri.pathSegments
        .lastWhere((part) => part.isNotEmpty, orElse: () => track.title),
    uri: uri,
    isDirectory: false,
  );
}
