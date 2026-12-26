import '../providers/library_provider.dart';
import 'audiobook.dart';
import 'music_track.dart';

/// Albums, artists and other views of the whole library, whatever search or
/// filter is active. Each view is computed on first use.
class LibraryIndex {
  LibraryIndex(this._all);

  static LibraryIndex? _latest;

  /// The library hands out a new list after each change, so its identity
  /// tells whether the last index is still current.
  static LibraryIndex of(LibraryProvider library) {
    final all = library.allTracks;
    final latest = _latest;
    if (latest != null && identical(latest._all, all)) return latest;
    return _latest = LibraryIndex(all);
  }

  static String bookId(Audiobook book) => '${book.title}\u0000${book.author}';

  final List<MusicTrack> _all;

  late final List<MusicTrack> tracks = LibraryProvider.sortTracks(
    _all.where((track) => !track.isAudiobook),
    TrackSort.title,
  );
  late final List<MusicTrack> favorites =
      tracks.where((track) => track.favorite).toList();
  late final List<MusicTrack> history =
      tracks.where((track) => track.lastPlayedAt != null).toList()
        ..sort((a, b) => b.lastPlayedAt!.compareTo(a.lastPlayedAt!));
  late final List<Audiobook> books =
      Audiobook.group(_all.where((track) => track.isAudiobook));

  // Tracks inside a group follow album, disc and track number.
  late final List<MusicTrack> _byAlbum =
      LibraryProvider.sortTracks(tracks, TrackSort.album);
  late final Map<String, List<MusicTrack>> albums =
      _group((track) => track.album);
  late final Map<String, List<MusicTrack>> artists =
      _group((track) => track.artist);
  late final Map<String, List<MusicTrack>> genres =
      _group((track) => track.genre);

  late final List<String> recentlyAddedAlbums =
      _albumNames(LibraryProvider.sortTracks(tracks, TrackSort.recent));
  late final List<String> recentlyPlayedAlbums = _albumNames(history);

  Map<String, List<MusicTrack>> _group(String Function(MusicTrack) name) {
    final groups = <String, List<MusicTrack>>{};
    for (final track in _byAlbum) {
      groups.putIfAbsent(name(track), () => []).add(track);
    }
    final keys = {
      for (final key in groups.keys) key: LibraryProvider.sortKey(key),
    };
    final names = groups.keys.toList()
      ..sort((a, b) => keys[a]!.compareTo(keys[b]!));
    return {for (final name in names) name: groups[name]!};
  }

  static List<String> _albumNames(List<MusicTrack> tracks) => {
        for (final track in tracks)
          if (track.album != MusicTrack.unknownAlbum) track.album,
      }.toList();
}
