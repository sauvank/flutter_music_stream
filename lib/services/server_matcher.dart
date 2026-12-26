import 'package:path/path.dart' as p;

import '../models/music_track.dart';
import '../models/remote_audio_entry.dart';

/// Links library tracks to the server files they were copied from, by their
/// tags and the files' paths. Returns track ids to server files. A doubtful
/// track is left out: no link is better than playing another song.
Map<String, RemoteAudioEntry> matchServerFiles(
  List<MusicTrack> tracks,
  List<RemoteAudioEntry> files,
) {
  final remotes = [for (final file in files) _Remote(file)];
  final byExtension = <String, List<_Remote>>{};
  for (final remote in remotes) {
    byExtension.putIfAbsent(remote.extension, () => []).add(remote);
  }
  final locals = [for (final track in tracks) _Local(track)];
  final links = <_Local, _Remote>{};
  final taken = <_Remote>{};

  // First by title, the surest pairs before the others.
  final pairs = <({int score, _Local local, _Remote remote})>[];
  for (final local in locals) {
    if (local.title.isEmpty) continue;
    for (final remote in byExtension[local.extension] ?? const <_Remote>[]) {
      final int title;
      if (remote.title == local.title) {
        title = 6;
      } else if (local.title.length >= 4 && remote.stem.contains(local.title)) {
        // The closer the lengths, the less else the name says.
        title = local.title.length * 2 >= remote.stem.length ? 4 : 3;
      } else if (remote.title.length >= 6 &&
          local.title.startsWith(remote.title)) {
        title = 3;
      } else {
        continue;
      }
      final album = remote.isIn(local.album);
      final artist = remote.mentions(local.artist);
      if (!album && !artist) continue;
      pairs.add((
        score: title +
            (album ? 3 : 0) +
            (artist ? 1 : 0) +
            (local.number != null && local.number == remote.number ? 2 : 0) +
            (local.disc != null && local.disc == remote.disc ? 1 : 0),
        local: local,
        remote: remote,
      ));
    }
  }
  pairs.sort((a, b) => b.score.compareTo(a.score));
  for (final pair in pairs) {
    if (links.containsKey(pair.local) || taken.contains(pair.remote)) continue;
    links[pair.local] = pair.remote;
    taken.add(pair.remote);
  }

  // Then, once an album is known to live in a folder, by track number: file
  // names may be translated or shortened.
  final folders = <String, Map<String, int>>{};
  links.forEach((local, remote) {
    final votes = folders.putIfAbsent(local.albumKey, () => {});
    votes[remote.folder] = (votes[remote.folder] ?? 0) + 1;
  });
  final byNumber = <String, List<_Remote>>{};
  for (final remote in remotes) {
    if (remote.number == null || taken.contains(remote)) continue;
    byNumber
        .putIfAbsent(
            '${remote.folder}|${remote.number}|${remote.extension}', () => [])
        .add(remote);
  }
  final claims = <_Remote, List<_Local>>{};
  for (final local in locals) {
    if (links.containsKey(local) || local.number == null) continue;
    final candidates = [
      for (final folder in folders[local.albumKey]?.entries ??
          const <MapEntry<String, int>>[])
        if (folder.value >= 3)
          ...?byNumber['${folder.key}|${local.number}|${local.extension}'],
    ];
    if (candidates.length == 1) {
      claims.putIfAbsent(candidates.single, () => []).add(local);
    }
  }
  claims.forEach((remote, claimants) {
    if (claimants.length == 1) links[claimants.single] = remote;
  });
  _alignImports(locals, remotes, links);
  return {
    for (final link in links.entries) link.key.id: link.value.entry,
  };
}

/// A folder import adds its files one by one in path order. Where the tracks
/// around one agree on how both orders line up, its rank names its file,
/// whatever its tags say.
void _alignImports(
  List<_Local> locals,
  List<_Remote> remotes,
  Map<_Local, _Remote> links,
) {
  final imported = [
    for (final local in locals)
      if (local.track.source == MusicSource.localImport) local,
  ]..sort((a, b) => a.track.addedAt.compareTo(b.track.addedAt));
  var best = const <_Local, _Remote>{};
  // The import may have run on a system with either path separator, which
  // sorts folders differently.
  for (final separator in const [r'\', '/']) {
    final keys = {
      for (final remote in remotes) remote: remote.path.join(separator),
    };
    final ordered = List.of(remotes)
      ..sort((a, b) => keys[a]!.compareTo(keys[b]!));
    final rank = {
      for (final (index, remote) in ordered.indexed) remote: index,
    };
    final anchors = <({int index, int shift})>[
      for (final (index, local) in imported.indexed)
        if (links[local] case final remote?)
          (index: index, shift: rank[remote]! - index),
    ];
    final aligned = <_Local, _Remote>{};
    var next = 0;
    for (final (index, local) in imported.indexed) {
      while (next < anchors.length && anchors[next].index < index) {
        next++;
      }
      final own = next < anchors.length && anchors[next].index == index;
      final around = [
        ...anchors.sublist(next < 4 ? 0 : next - 4, next),
        ...anchors.skip(own ? next + 1 : next).take(4),
      ];
      final votes = <int, int>{};
      for (final anchor in around) {
        votes[anchor.shift] = (votes[anchor.shift] ?? 0) + 1;
      }
      for (final vote in votes.entries) {
        final target = index + vote.key;
        if (vote.value < 4 ||
            vote.value * 4 < around.length * 3 ||
            target < 0 ||
            target >= ordered.length ||
            ordered[target].extension != local.extension) {
          continue;
        }
        aligned[local] = ordered[target];
      }
    }
    if (aligned.length > best.length) best = aligned;
  }
  final claimed = best.values.toSet();
  links
    ..removeWhere((_, remote) => claimed.contains(remote))
    ..addAll(best);
}

/// What a server file's path tells about it, until its tags are read:
/// `Artist - Album (2015)/CD2/04 - Title.flac`.
MusicTrack trackFromServerFile(RemoteAudioEntry file, DateTime addedAt) {
  final remote = _Remote(file);
  final parts = remote.path;
  var folder = parts.length > 1 ? parts[parts.length - 2] : null;
  if (folder != null && _disc.hasMatch(folder) && parts.length > 2) {
    folder = parts[parts.length - 3];
  }
  var album =
      folder?.replaceAll(RegExp(r'\s*[(\[](?:\d{4}|Hi-Res)[)\]]'), '').trim();
  String? artist;
  final dash = album?.indexOf(' - ') ?? -1;
  if (dash > 0) {
    artist = album!.substring(0, dash).trim();
    album = album.substring(dash + 3).trim();
  }
  var title = remote.rawTitle;
  final separator = title.indexOf(' - ');
  if (separator > 0) {
    artist = title.substring(0, separator).trim();
    title = title.substring(separator + 3).trim();
  }
  return MusicTrack(
    id: 'remote:${file.uri}',
    title: title.isEmpty ? MusicTrack.untitled : title,
    artist: artist ?? MusicTrack.unknownArtist,
    album: album == null || album.isEmpty ? MusicTrack.unknownAlbum : album,
    trackNumber: remote.number,
    discNumber: remote.disc,
    uri: file.uri.toString(),
    sourceUri: file.uri.toString(),
    source: MusicSource.serverStream,
    addedAt: addedAt,
  );
}

final _disc = RegExp(r'(?:^|[\s/-])(?:cd|disc|disque|disk)\s*(\d{1,2})\b',
    caseSensitive: false);
final _number = RegExp(r'^[(\[]?(\d{1,3})[)\]]?[\s._-]+(?=\S)');
final _noise = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

String _plain(String value) => value.toLowerCase().replaceAll(_noise, '');

class _Remote {
  _Remote(this.entry) {
    path = [
      for (final segment in entry.uri.pathSegments)
        if (segment.isNotEmpty) segment,
    ];
    final name = path.isEmpty ? entry.name : path.last;
    extension = p.extension(name).toLowerCase();
    final base = p.basenameWithoutExtension(name).replaceAll('_', ' ').trim();
    final leading = _number.firstMatch(base);
    number = leading == null ? null : int.parse(leading[1]!);
    rawTitle = leading == null ? base : base.substring(leading.end).trim();
    title = _plain(rawTitle);
    stem = _plain(base);
    folder = path.length < 2 ? '' : path.sublist(0, path.length - 1).join('/');
    where = _plain(folder);
    disc = switch (_disc.allMatches(folder).lastOrNull) {
      final match? => int.parse(match[1]!),
      _ => null,
    };
  }

  final RemoteAudioEntry entry;
  late final List<String> path;
  late final String extension;
  late final String rawTitle;
  late final String title;
  late final String stem;
  late final String folder;
  late final String where;
  late final int? number;
  late final int? disc;

  bool isIn(String album) => album.length >= 2 && where.contains(album);
  bool mentions(String artist) =>
      artist.length >= 2 && (where.contains(artist) || stem.contains(artist));
}

class _Local {
  _Local(this.track)
      : id = track.id,
        title = _plain(track.title),
        artist = track.artist == MusicTrack.unknownArtist
            ? ''
            : _plain(track.artist),
        album = track.album == MusicTrack.unknownAlbum
            ? ''
            : _plain(track.album.replaceAll(_disc, '')),
        albumKey = '${track.album}|${track.discNumber}',
        number = track.trackNumber,
        disc = track.discNumber,
        extension =
            p.extension(Uri.tryParse(track.uri)?.path ?? '').toLowerCase();

  final MusicTrack track;
  final String id;
  final String title;
  final String artist;
  final String album;
  final String albumKey;
  final int? number;
  final int? disc;
  final String extension;
}
