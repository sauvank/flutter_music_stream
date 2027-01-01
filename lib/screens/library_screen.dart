import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/audiobook.dart';
import '../models/music_playlist.dart';
import '../models/music_track.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/sync_provider.dart';
import '../widgets/audiobook_position_gate.dart';
import '../widgets/track_artwork.dart';
import 'desktop/desktop_navigation.dart';
import 'home_screen.dart';
import '../widgets/import_music_sheet.dart';
import '../widgets/sync_sheet.dart';
import '../l10n/l10n.dart';

// Chip order: the most used views first, so the row's first screen shows
// them and the cut-off chip at its edge hints that it scrolls.
enum _LibraryMode {
  tracks,
  albums,
  artists,
  audiobooks,
  playlists,
  history,
  genres,
}

extension on _LibraryMode {
  String label(AppLocalizations l10n) => switch (this) {
        _LibraryMode.tracks => l10n.modeTracks,
        _LibraryMode.audiobooks => l10n.modeAudiobooks,
        _LibraryMode.history => l10n.modeHistory,
        _LibraryMode.artists => l10n.modeArtists,
        _LibraryMode.albums => l10n.modeAlbums,
        _LibraryMode.genres => l10n.modeGenres,
        _LibraryMode.playlists => l10n.modePlaylists,
      };

  IconData get icon => switch (this) {
        _LibraryMode.tracks => Icons.music_note_rounded,
        _LibraryMode.audiobooks => Icons.menu_book_rounded,
        _LibraryMode.history => Icons.history_rounded,
        _LibraryMode.artists => Icons.mic_external_on_rounded,
        _LibraryMode.albums => Icons.album_rounded,
        _LibraryMode.genres => Icons.auto_awesome_rounded,
        _LibraryMode.playlists => Icons.queue_music_rounded,
      };

  String valueFor(MusicTrack track) => switch (this) {
        _LibraryMode.tracks => track.title,
        _LibraryMode.audiobooks => '',
        _LibraryMode.history => '',
        _LibraryMode.artists => track.artist,
        _LibraryMode.albums => track.album,
        _LibraryMode.genres => track.genre,
        _LibraryMode.playlists => '',
      };
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => LibraryScreenState();
}

class LibraryScreenState extends State<LibraryScreen> {
  _LibraryMode _mode = _LibraryMode.tracks;
  final _TrackSelection _selection = _TrackSelection();
  late final _search =
      TextEditingController(text: context.read<LibraryProvider>().query);
  final _searchFocus = FocusNode();
  final _selectedChip = GlobalKey();
  bool _wasSearching = false;

  @override
  void initState() {
    super.initState();
    // Recent searches only show while the empty field has focus.
    _searchFocus.addListener(() => setState(() {}));
  }

  void _applySearch(String value) {
    _search.text = value;
    final library = context.read<LibraryProvider>()..setQuery(value);
    if (value.isNotEmpty) library.rememberSearch(value);
  }

  void _revealSelectedChip() =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final chip = _selectedChip.currentContext;
        final box = chip?.findRenderObject();
        if (chip == null || !chip.mounted || box == null) return;
        // Only the chip row: the page itself must not move.
        Scrollable.of(chip).position.ensureVisible(box, alignment: .5);
      });

  /// Consumes a system back press to undo, one step at a time, what narrows
  /// the library: selection, search, favorites filter, then the chosen view.
  bool handleBack() {
    final library = context.read<LibraryProvider>();
    if (_selection.active) {
      _selection.clear();
    } else if (library.query.isNotEmpty) {
      _applySearch('');
      _searchFocus.unfocus();
    } else if (library.favoritesOnly) {
      library.toggleFavoritesFilter();
    } else if (_mode != _LibraryMode.tracks) {
      setState(() => _mode = _LibraryMode.tracks);
      _revealSelectedChip();
    } else {
      return false;
    }
    return true;
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
        value: _selection,
        child: Stack(
          children: [
            _content(context),
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: _SelectionBar(
                visible: switch (_mode) {
                  _LibraryMode.tracks =>
                    context.watch<LibraryProvider>().tracks,
                  _LibraryMode.history =>
                    context.watch<LibraryProvider>().listeningHistory,
                  _LibraryMode.audiobooks =>
                    context.watch<LibraryProvider>().audiobooks,
                  _ => const <MusicTrack>[],
                },
              ),
            ),
          ],
        ),
      );

  Widget _content(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final searching = library.query.trim().isNotEmpty;
    // The chip row is rebuilt scrolled to its start when a search ends; bring
    // the selected view back into sight.
    if (_wasSearching && !searching) _revealSelectedChip();
    _wasSearching = searching;
    final tracks =
        _mode == _LibraryMode.playlists ? const <MusicTrack>[] : library.tracks;
    final history = _mode == _LibraryMode.history
        ? library.listeningHistory
        : const <MusicTrack>[];
    final groups = _mode == _LibraryMode.tracks ||
            _mode == _LibraryMode.audiobooks ||
            _mode == _LibraryMode.history ||
            _mode == _LibraryMode.playlists
        ? const <String, List<MusicTrack>>{}
        : _group(tracks, _mode);
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _LibraryHeader(
            count: library.trackCount,
            importing: library.isImporting || library.isDeleting,
            importProgress: library.importProgress,
            favoritesOnly: library.favoritesOnly,
            onImport: () => showMusicImportSheet(context),
            onFavorites: library.toggleFavoritesFilter,
            onDeleteAll: library.trackCount == 0 ||
                    library.isImporting ||
                    library.isDeleting
                ? null
                : () => confirmDeleteDownloads(context),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          sliver: SliverToBoxAdapter(
            child: SearchBar(
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              elevation: const WidgetStatePropertyAll(0),
              backgroundColor: WidgetStatePropertyAll(
                Theme.of(context)
                    .colorScheme
                    .surfaceContainerHigh
                    .withValues(alpha: .72),
              ),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 18),
              ),
              controller: _search,
              focusNode: _searchFocus,
              hintText: context.l10n.searchHint,
              leading: const Icon(Icons.search_rounded),
              trailing: [
                if (library.query.isNotEmpty)
                  IconButton(
                    tooltip: context.l10n.clearSearch,
                    onPressed: () => _applySearch(''),
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
              onChanged: library.setQuery,
              onSubmitted: library.rememberSearch,
            ),
          ),
        ),
        if (_searchFocus.hasFocus &&
            library.query.isEmpty &&
            library.recentSearches.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            sliver: SliverToBoxAdapter(
              child: _RecentSearches(
                searches: library.recentSearches,
                onSelected: _applySearch,
                onClear: library.clearRecentSearches,
              ),
            ),
          ),
        // A search covers the whole library, so the view chips step aside.
        if (searching)
          ..._searchSlivers(context, library)
        else ...[
          SliverToBoxAdapter(
            child: SizedBox(
              height: 54,
              // Fades the trailing edge: the row scrolls to more views.
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0, .86, 1],
                ).createShader(bounds),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 48, 4),
                  scrollDirection: Axis.horizontal,
                  itemCount: _LibraryMode.values.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final mode = _LibraryMode.values[index];
                    return ChoiceChip(
                      key: _mode == mode ? _selectedChip : null,
                      selected: _mode == mode,
                      showCheckmark: false,
                      avatar: Icon(mode.icon, size: 18),
                      label: Text(mode.label(context.l10n)),
                      onSelected: (_) {
                        _selection.clear();
                        setState(() => _mode = mode);
                      },
                    );
                  },
                ),
              ),
            ),
          ),
          ..._browseSlivers(context, library, tracks, history, groups),
        ],
      ],
    );
  }

  List<Widget> _browseSlivers(
    BuildContext context,
    LibraryProvider library,
    List<MusicTrack> tracks,
    List<MusicTrack> history,
    Map<String, List<MusicTrack>> groups,
  ) =>
      [
        if (_mode == _LibraryMode.playlists) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
            sliver: SliverToBoxAdapter(
              child: _SectionTitle(
                title: context.l10n.yourPlaylists,
                detail: context.l10n.playlistCount(library.playlists.length),
                action: FilledButton.tonalIcon(
                  onPressed: () => createPlaylistDialog(context),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.l10n.create),
                ),
              ),
            ),
          ),
          if (library.playlists.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyPlaylists(onCreate: () => createPlaylistDialog(context)),
            )
          else if (library.matchingPlaylists.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: _NoResults(),
            )
          else
            _PlaylistGrid(playlists: library.matchingPlaylists),
          const SliverToBoxAdapter(child: SizedBox(height: 190)),
        ] else if (library.trackCount == 0)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _EmptyLibrary(importing: library.isImporting),
          )
        else if (tracks.isEmpty && _mode != _LibraryMode.audiobooks)
          SliverFillRemaining(
            hasScrollBody: false,
            child: library.favoritesOnly
                ? _NoResults(
                    icon: Icons.favorite_border_rounded,
                    title: context.l10n.favoritesEmpty,
                    hint: context.l10n.favoritesEmptyHint,
                  )
                : const _NoResults(),
          )
        else if (_mode == _LibraryMode.history) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
            sliver: SliverToBoxAdapter(
              child: _SectionTitle(
                title: context.l10n.recentlyPlayed,
                detail: context.l10n.trackCount(history.length),
                action: history.isEmpty
                    ? null
                    : TextButton.icon(
                        onPressed: () =>
                            context.read<PlayerProvider>().playAll(history),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(context.l10n.playAll),
                      ),
              ),
            ),
          ),
          if (history.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyHistory(),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 190),
              sliver: SliverList.builder(
                itemCount: history.length,
                itemBuilder: (context, index) => _StaggeredEntry(
                  index: index,
                  child: _TrackTile(track: history[index], queue: history),
                ),
              ),
            ),
        ] else if (_mode == _LibraryMode.audiobooks) ...[
          ..._audiobookSlivers(context, library.audiobookGroups),
        ] else if (_mode == _LibraryMode.tracks) ...[
          if (!library.favoritesOnly)
            SliverToBoxAdapter(child: _RecentAlbums(tracks: tracks)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 10),
            sliver: SliverToBoxAdapter(
              child: _SectionTitle(
                title: library.favoritesOnly
                    ? context.l10n.yourFavorites
                    : context.l10n.allTracks,
                detail: context.l10n.tracksSortedBy(
                  context.l10n.trackCount(tracks.length),
                  _sortLabel(context.l10n, library.sort).toLowerCase(),
                ),
                action: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PopupMenuButton<TrackSort>(
                      tooltip: context.l10n.sortBy(
                        _sortLabel(context.l10n, library.sort).toLowerCase(),
                      ),
                      icon: const Icon(Icons.sort_rounded),
                      initialValue: library.sort,
                      onSelected: library.setSort,
                      itemBuilder: (_) => [
                        for (final value in TrackSort.values)
                          CheckedPopupMenuItem(
                            value: value,
                            checked: value == library.sort,
                            child: Text(_sortLabel(context.l10n, value)),
                          ),
                      ],
                    ),
                    // An icon: with a label the row squeezed "Tous les
                    // morceaux" onto two lines on a 360 dp phone.
                    IconButton.filledTonal(
                      tooltip: context.l10n.shuffle,
                      onPressed: () =>
                          context.read<PlayerProvider>().playShuffled(tracks),
                      icon: const Icon(Icons.shuffle_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 190),
            sliver: SliverList.builder(
              itemCount: tracks.length,
              itemBuilder: (context, index) => _StaggeredEntry(
                index: index,
                child: _TrackTile(track: tracks[index], queue: tracks),
              ),
            ),
          ),
        ] else ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
            sliver: SliverToBoxAdapter(
              child: _SectionTitle(
                title: _mode.label(context.l10n),
                detail: switch (_mode) {
                  _LibraryMode.albums => context.l10n.albumCount(groups.length),
                  _LibraryMode.artists =>
                    context.l10n.artistCount(groups.length),
                  _ => context.l10n.genreCount(groups.length),
                },
              ),
            ),
          ),
          _GroupGrid(groups: groups, mode: _mode),
          const SliverToBoxAdapter(child: SizedBox(height: 190)),
        ],
      ];

  List<Widget> _audiobookSlivers(BuildContext context, List<Audiobook> books) {
    if (books.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                context.l10n.audiobooksEmpty,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ];
    }
    final listening =
        books.where((book) => book.started && !book.finished).toList();
    final others =
        books.where((book) => !book.started || book.finished).toList();
    List<Widget> section(String title, List<Audiobook> items) => [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
            sliver: SliverToBoxAdapter(
              child: _SectionTitle(
                title: title,
                detail: context.l10n.audiobookBookCount(items.length),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverList.builder(
              itemCount: items.length,
              itemBuilder: (context, index) => _StaggeredEntry(
                index: index,
                child: _AudiobookTile(book: items[index]),
              ),
            ),
          ),
        ];
    return [
      if (listening.isNotEmpty)
        ...section(context.l10n.audiobooksInProgress, listening),
      if (others.isNotEmpty)
        ...section(
          listening.isEmpty
              ? _LibraryMode.audiobooks.label(context.l10n)
              : context.l10n.audiobooksAll,
          others,
        ),
      const SliverToBoxAdapter(child: SizedBox(height: 190)),
    ];
  }

  /// Results from every view at once: a search should never depend on which
  /// chip happened to be selected.
  List<Widget> _searchSlivers(BuildContext context, LibraryProvider library) {
    final query = library.query.trim();
    final tracks = library.tracks;
    final books = library.audiobookGroups;
    final playlists = library.matchingPlaylists;
    Map<String, List<MusicTrack>> named(String Function(MusicTrack) name) => {
          for (final entry
              in _group(tracks, _LibraryMode.tracks, by: name).entries)
            if (entry.key != MusicTrack.unknownArtist &&
                entry.key != MusicTrack.unknownAlbum &&
                LibraryProvider.matchesQuery(entry.key, query))
              entry.key: entry.value,
        };
    final artists = named((track) => track.artist);
    final albums = named((track) => track.album);
    if (tracks.isEmpty && books.isEmpty && playlists.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _NoResults(query: query),
        ),
      ];
    }
    Widget title(String text, int count, {Widget? action}) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: _SectionTitle(
            title: text,
            detail: count.toString(),
            action: action,
          ),
        );
    return [
      if (playlists.isNotEmpty)
        SliverToBoxAdapter(child: _PlaylistResults(playlists: playlists)),
      if (artists.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: title(context.l10n.modeArtists, artists.length),
        ),
        SliverToBoxAdapter(
          child: _CollectionRow(groups: artists, circularArtwork: true),
        ),
      ],
      if (albums.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: title(context.l10n.modeAlbums, albums.length),
        ),
        SliverToBoxAdapter(child: _CollectionRow(groups: albums)),
      ],
      if (books.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: title(context.l10n.modeAudiobooks, books.length),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverList.builder(
            itemCount: books.length,
            itemBuilder: (context, index) => _AudiobookTile(book: books[index]),
          ),
        ),
      ],
      if (tracks.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: title(
            context.l10n.modeTracks,
            tracks.length,
            action: TextButton.icon(
              onPressed: () => context.read<PlayerProvider>().playAll(tracks),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(context.l10n.playAll),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) => _StaggeredEntry(
              index: index,
              child: _TrackTile(track: tracks[index], queue: tracks),
            ),
          ),
        ),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: 190)),
    ];
  }

  Map<String, List<MusicTrack>> _group(
    List<MusicTrack> tracks,
    _LibraryMode mode, {
    String Function(MusicTrack)? by,
  }) {
    final grouped = <String, List<MusicTrack>>{};
    for (final track in tracks) {
      grouped.putIfAbsent((by ?? mode.valueFor)(track), () => []).add(track);
    }
    for (final values in grouped.values) {
      values.sort((a, b) {
        final disc = (a.discNumber ?? 0).compareTo(b.discNumber ?? 0);
        return disc != 0
            ? disc
            : (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
      });
    }
    final entries = grouped.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return Map.fromEntries(entries);
  }
}

class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({
    required this.count,
    required this.importing,
    this.importProgress,
    required this.favoritesOnly,
    required this.onImport,
    required this.onFavorites,
    required this.onDeleteAll,
  });

  final int count;
  final bool importing;
  final ({int completed, int total})? importProgress;
  final bool favoritesOnly;
  final VoidCallback onImport;
  final VoidCallback onFavorites;
  final VoidCallback? onDeleteAll;

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncProvider?>();
    final canSync = sync != null && sync.enabled;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF7C4DFF), Color(0xFFFF4D8D)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x557C4DFF),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child:
                    const Icon(Icons.graphic_eq_rounded, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // One line each: on a 360 dp phone with three header
                    // buttons both labels wrapped mid-word.
                    Text(
                      context.l10n.yourLibrary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            letterSpacing: 1.8,
                            fontWeight: FontWeight.w800,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        count == 0 ? 'MusicStream' : _greeting(context.l10n),
                        maxLines: 1,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: favoritesOnly
                    ? context.l10n.showAll
                    : context.l10n.favorites,
                onPressed: onFavorites,
                icon: Icon(favoritesOnly
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded),
              ),
              IconButton.filled(
                tooltip: context.l10n.importTracks,
                onPressed: importing ? null : onImport,
                icon: importing
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_rounded),
              ),
              // Deleting lives behind a menu, away from everyday buttons.
              if (count > 0 || canSync)
                PopupMenuButton<VoidCallback>(
                  tooltip: context.l10n.libraryMoreOptions,
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (action) => action(),
                  itemBuilder: (menuContext) => [
                    // The header's own context outlives the closing menu.
                    if (canSync)
                      PopupMenuItem(
                        value: () => syncNowWithFeedback(context),
                        enabled: !sync.busy,
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.sync_rounded),
                          title: Text(context.l10n.syncNow),
                          subtitle: Text(syncStatusText(context, sync)),
                        ),
                      ),
                    if (count > 0)
                      PopupMenuItem(
                        value: onDeleteAll,
                        enabled: onDeleteAll != null,
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.delete_sweep_outlined,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          title: Text(context.l10n.deleteDownloadsMenu),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          // No headline: the welcome card below has its own title, and
          // this one pushed its "Add my music" button under the
          // navigation bar on a 360 dp phone.
          if (importProgress case final progress? when progress.total > 0) ...[
            const SizedBox(height: 14),
            Text(
              context.l10n.importProgress(progress.completed, progress.total),
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress.completed / progress.total,
                minHeight: 4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _greeting(AppLocalizations l10n) {
    final hour = DateTime.now().hour;
    if (hour < 12) return l10n.goodMorning;
    if (hour < 18) return l10n.goodAfternoon;
    return l10n.goodEvening;
  }
}

/// The latest additions as albums: eight cards from one freshly imported
/// album said less than one card per album.
class _RecentAlbums extends StatelessWidget {
  const _RecentAlbums({required this.tracks});
  final List<MusicTrack> tracks;

  @override
  Widget build(BuildContext context) {
    final recent = List<MusicTrack>.of(tracks)
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    final albums = <String, List<MusicTrack>>{};
    for (final track in recent) {
      // By album alone: a compilation is one album, not one per artist.
      final key = track.album == MusicTrack.unknownAlbum
          ? 'track\u0000${track.id}'
          : track.album;
      if (albums.length == 8 && !albums.containsKey(key)) break;
      albums.putIfAbsent(key, () => []).add(track);
    }
    // Every track of a listed album, not only the recent ones, in order.
    final entries = [
      for (final group in albums.values)
        group.first.album == MusicTrack.unknownAlbum
            ? group
            : (tracks
                .where((track) => track.album == group.first.album)
                .toList()
              ..sort(albumOrder)),
    ];
    final latest = [for (final group in entries) ...group];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
          child: _SectionTitle(
            title: context.l10n.recentlyAdded,
            action: TextButton.icon(
              onPressed: () => context.read<PlayerProvider>().playAll(latest),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(context.l10n.playAll),
            ),
          ),
        ),
        SizedBox(
          height: 226,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final group = entries[index];
              final first = group.first;
              final single = first.album == MusicTrack.unknownAlbum;
              return SizedBox(
                width: 158,
                child: InkWell(
                  onTap: () => single
                      ? playWithPositionCheck(context, first, group)
                      : _openCollection(context, first.album, group),
                  borderRadius: BorderRadius.circular(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        children: [
                          TrackArtwork(
                            track: first,
                            size: 158,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          Positioned(
                            right: 6,
                            bottom: 6,
                            child: IconButton.filled(
                              tooltip: context.l10n.playCollection,
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: const Color(0xFF171221),
                              ),
                              onPressed: () =>
                                  context.read<PlayerProvider>().playAll(group),
                              icon: const Icon(Icons.play_arrow_rounded),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        single ? first.title : first.album,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        single
                            ? context.l10n.metadata(first.artist)
                            : '${group.every((track) => track.artist == first.artist) ? context.l10n.metadata(first.artist) : context.l10n.variousArtists} · '
                                '${context.l10n.trackCount(group.length)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

int albumOrder(MusicTrack a, MusicTrack b) {
  final disc = (a.discNumber ?? 0).compareTo(b.discNumber ?? 0);
  if (disc != 0) return disc;
  final number = (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
  return number != 0 ? number : Audiobook.naturalCompare(a.title, b.title);
}

void _openCollection(
  BuildContext context,
  String title,
  List<MusicTrack> tracks,
) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _CollectionScreen(title: title, tracks: tracks),
    ));

/// A horizontal strip of artist or album cards, for search results.
class _CollectionRow extends StatelessWidget {
  const _CollectionRow({required this.groups, this.circularArtwork = false});
  final Map<String, List<MusicTrack>> groups;
  final bool circularArtwork;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 196,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          scrollDirection: Axis.horizontal,
          itemCount: groups.length,
          separatorBuilder: (_, __) => const SizedBox(width: 2),
          itemBuilder: (context, index) {
            final entry = groups.entries.elementAt(index);
            return SizedBox(
              width: 148,
              child: _CollectionCard(
                title: entry.key,
                tracks: entry.value,
                circularArtwork: circularArtwork,
              ),
            );
          },
        ),
      );
}

/// One audiobook: progress across all of its chapters and a single button
/// that resumes where listening stopped.
class _AudiobookTile extends StatelessWidget {
  const _AudiobookTile({required this.book});
  final Audiobook book;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = book.progress;
    final resume = book.resumeChapter;
    final details = [
      if (book.chapters.length > 1)
        l10n.audiobookChapters(book.chapters.length),
      if (book.finished)
        l10n.audiobookFinished
      else if (progress != null)
        l10n.audiobookProgress((progress * 100).floor()),
    ].join(' · ');
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      color: Theme.of(context)
          .colorScheme
          .surfaceContainerHigh
          .withValues(alpha: .55),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => book.chapters.length == 1
            ? resumeAudiobook(context, book)
            : _openCollection(context, book.title, book.chapters),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              TrackArtwork(
                track: resume,
                size: 64,
                borderRadius: BorderRadius.circular(16),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.metadata(book.author),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (progress != null && !book.finished) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // On a phone a labelled button squeezed the title onto two
              // lines; the icon keeps the label as its tooltip.
              if (MediaQuery.sizeOf(context).width < 420)
                IconButton.filledTonal(
                  tooltip: book.started && !book.finished
                      ? l10n.audiobookResume
                      : l10n.audiobookListen,
                  onPressed: () => resumeAudiobook(context, book),
                  icon: const Icon(Icons.play_arrow_rounded),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: () => resumeAudiobook(context, book),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(book.started && !book.finished
                      ? l10n.audiobookResume
                      : l10n.audiobookListen),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Continues [book] at its resume point and runs on through its chapters.
Future<void> resumeAudiobook(BuildContext context, Audiobook book) =>
    playWithPositionCheck(context, book.resumeChapter, book.chapters);

class _GroupGrid extends StatelessWidget {
  const _GroupGrid({required this.groups, required this.mode});
  final Map<String, List<MusicTrack>> groups;
  final _LibraryMode mode;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = math.max(2, constraints.crossAxisExtent ~/ 210);
          return SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                childAspectRatio: .76,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              itemCount: groups.length,
              itemBuilder: (context, index) {
                final entry = groups.entries.elementAt(index);
                return _CollectionCard(
                  title: entry.key,
                  tracks: entry.value,
                  circularArtwork: mode == _LibraryMode.artists,
                );
              },
            ),
          );
        },
      );
}

class _CollectionCard extends StatelessWidget {
  const _CollectionCard({
    required this.title,
    required this.tracks,
    required this.circularArtwork,
  });
  final String title;
  final List<MusicTrack> tracks;
  final bool circularArtwork;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => _CollectionScreen(title: title, tracks: tracks),
          )),
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => TrackArtwork(
                      track: tracks.first,
                      size: constraints.maxWidth,
                      borderRadius: BorderRadius.circular(
                          circularArtwork ? constraints.maxWidth : 24),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.metadata(title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  context.l10n.trackCount(tracks.length),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      );
}

/// Opens the list of every library track by [artist], ready to play.
void showArtistTracks(BuildContext context, String artist) {
  final desktop = context.read<DesktopNavigator?>();
  if (desktop != null) {
    desktop.go(DesktopPage(DesktopView.artist, artist));
    return;
  }
  final tracks = context
      .read<LibraryProvider>()
      .allTracks
      .where((track) => track.artist == artist)
      .toList();
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => _CollectionScreen(title: artist, tracks: tracks),
  ));
}

class _CollectionScreen extends StatelessWidget {
  const _CollectionScreen({required this.title, required this.tracks});
  final String title;
  final List<MusicTrack> tracks;

  @override
  Widget build(BuildContext context) {
    final available = {
      for (final track in context.watch<LibraryProvider>().allTracks)
        track.id: track,
    };
    final visible =
        tracks.map((track) => available[track.id]).nonNulls.toList();
    final books = visible.every((track) => track.isAudiobook)
        ? Audiobook.group(visible)
        : const <Audiobook>[];
    final book = books.length == 1 ? books.single : null;
    return Scaffold(
      // Pushed over the tabs: without this the playback controls vanished.
      bottomNavigationBar: const _PageMiniPlayer(),
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            expandedHeight: 310,
            pinned: true,
            // Dark in both states: the title sits on the artwork's dark
            // gradient when expanded and stays legible once collapsed.
            backgroundColor: const Color(0xFF0D0C14),
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: context.l10n.shufflePlay,
                onPressed: visible.isEmpty
                    ? null
                    : () =>
                        context.read<PlayerProvider>().playShuffled(visible),
                icon: const Icon(Icons.shuffle_rounded),
              ),
              IconButton.filledTonal(
                tooltip: context.l10n.playCollection,
                onPressed: visible.isEmpty
                    ? null
                    // A single book resumes where it stopped.
                    : book != null
                        ? () => resumeAudiobook(context, book)
                        : () => context.read<PlayerProvider>().playAll(visible),
                icon: const Icon(Icons.play_arrow_rounded),
              ),
              const SizedBox(width: 12),
            ],
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                context.l10n.metadata(title),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                // Explicit: the large app bar ignored its foreground colour
                // and drew a dark title on the artwork's dark gradient.
                style: const TextStyle(color: Colors.white),
              ),
              background: visible.isEmpty
                  ? null
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        TrackArtwork(track: visible.first),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.transparent, Color(0xCC0D0C14)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
            sliver: SliverList.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) =>
                  _TrackTile(track: visible[index], queue: visible),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaylistGrid extends StatelessWidget {
  const _PlaylistGrid({required this.playlists});
  final List<MusicPlaylist> playlists;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = math.max(2, constraints.crossAxisExtent ~/ 210);
          return SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                childAspectRatio: .88,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              itemCount: playlists.length,
              itemBuilder: (context, index) =>
                  _PlaylistCard(playlist: playlists[index]),
            ),
          );
        },
      );
}

class _RecentSearches extends StatelessWidget {
  const _RecentSearches({
    required this.searches,
    required this.onSelected,
    required this.onClear,
  });
  final List<String> searches;
  final ValueChanged<String> onSelected;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(context.l10n.recentSearches,
                    style: Theme.of(context).textTheme.labelLarge),
              ),
              TextButton(
                onPressed: onClear,
                child: Text(context.l10n.clearRecentSearches),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final search in searches)
                ActionChip(
                  avatar: const Icon(Icons.history_rounded, size: 18),
                  label: Text(search),
                  onPressed: () => onSelected(search),
                ),
            ],
          ),
        ],
      );
}

/// Playlists matching the search, above the matching tracks.
class _PlaylistResults extends StatelessWidget {
  const _PlaylistResults({required this.playlists});
  final List<MusicPlaylist> playlists;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: _SectionTitle(
              title: context.l10n.modePlaylists,
              detail: context.l10n.playlistCount(playlists.length),
            ),
          ),
          SizedBox(
            height: 200,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: playlists.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, index) => SizedBox(
                width: 160,
                child: _PlaylistCard(playlist: playlists[index]),
              ),
            ),
          ),
        ],
      );
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({required this.playlist});
  final MusicPlaylist playlist;

  @override
  Widget build(BuildContext context) {
    final tracks = context.watch<LibraryProvider>().tracksForPlaylist(playlist);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => _PlaylistScreen(playlistId: playlist.id),
        )),
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Container(
                      width: double.infinity,
                      height: double.infinity,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF7C4DFF), Color(0xFFE43F83)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: tracks.isEmpty
                          ? const Icon(Icons.queue_music_rounded,
                              size: 56, color: Colors.white)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: TrackArtwork(track: tracks.first),
                            ),
                    ),
                    if (tracks.isNotEmpty)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: IconButton.filled(
                          tooltip: context.l10n.shuffle,
                          onPressed: () => context
                              .read<PlayerProvider>()
                              .playShuffled(tracks),
                          icon: const Icon(Icons.shuffle_rounded),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(context.l10n.trackCount(tracks.length),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistScreen extends StatefulWidget {
  const _PlaylistScreen({required this.playlistId});
  final String playlistId;

  @override
  State<_PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<_PlaylistScreen> {
  var _reordering = false;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final index =
        library.playlists.indexWhere((item) => item.id == widget.playlistId);
    if (index == -1) return const SizedBox.shrink();
    final playlist = library.playlists[index];
    final tracks = library.tracksForPlaylist(playlist);
    final reordering = _reordering && tracks.length > 1;
    return Scaffold(
      bottomNavigationBar: const _PageMiniPlayer(),
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            pinned: true,
            title: Text(playlist.name),
            actions: [
              if (reordering)
                IconButton(
                  tooltip: context.l10n.done,
                  onPressed: () => setState(() => _reordering = false),
                  icon: const Icon(Icons.check_rounded),
                )
              else ...[
                IconButton(
                  tooltip: context.l10n.addTracks,
                  onPressed: () => selectPlaylistTracks(context, playlist),
                  icon: const Icon(Icons.playlist_add_rounded),
                ),
                PopupMenuButton<String>(
                  onSelected: (action) async {
                    if (action == 'edit') {
                      await editPlaylistDialog(context, playlist);
                    } else if (action == 'reorder') {
                      setState(() => _reordering = true);
                    } else if (action == 'delete' &&
                        await confirmDeletePlaylist(context, playlist.name)) {
                      if (!context.mounted) return;
                      await context
                          .read<LibraryProvider>()
                          .deletePlaylist(playlist.id);
                      if (context.mounted) Navigator.of(context).pop();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                        value: 'edit', child: Text(context.l10n.edit)),
                    if (tracks.length > 1)
                      PopupMenuItem(
                        value: 'reorder',
                        child: Text(context.l10n.reorder),
                      ),
                    PopupMenuItem(
                        value: 'delete', child: Text(context.l10n.delete)),
                  ],
                ),
              ],
            ],
          ),
          if (playlist.description.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Text(
                  playlist.description,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                ),
              ),
            ),
          if (tracks.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child:
                  _EmptyPlaylist(onAdd: () => selectPlaylistTracks(context, playlist)),
            )
          else if (reordering) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              sliver: SliverToBoxAdapter(
                child: Text(
                  context.l10n.reorderHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
              sliver: SliverReorderableList(
                itemCount: tracks.length,
                onReorderStart: (_) => HapticFeedback.mediumImpact(),
                onReorder: (oldIndex, newIndex) {
                  if (newIndex > oldIndex) newIndex--;
                  context
                      .read<LibraryProvider>()
                      .movePlaylistTrack(playlist.id, oldIndex, newIndex);
                },
                itemBuilder: (context, index) => _ReorderableTrackTile(
                  key: ValueKey(tracks[index].id),
                  track: tracks[index],
                  index: index,
                ),
              ),
            ),
          ] else ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              sliver: SliverToBoxAdapter(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: () =>
                          context.read<PlayerProvider>().playAll(tracks),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(context.l10n.playAll),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          context.read<PlayerProvider>().playShuffled(tracks),
                      icon: const Icon(Icons.shuffle_rounded),
                      label: Text(context.l10n.shuffle),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
              sliver: SliverList.builder(
                itemCount: tracks.length,
                itemBuilder: (context, index) => _TrackTile(
                  track: tracks[index],
                  queue: tracks,
                  playlistId: playlist.id,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReorderableTrackTile extends StatelessWidget {
  const _ReorderableTrackTile({
    super.key,
    required this.track,
    required this.index,
  });
  final MusicTrack track;
  final int index;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Material(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainer
              .withValues(alpha: .48),
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                TrackArtwork(
                  track: track,
                  size: 48,
                  borderRadius: BorderRadius.circular(14),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Text(context.l10n.metadata(track.artist),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.drag_handle_rounded),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.importing});
  final bool importing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 180),
        child: Center(
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 620),
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6C44E9), Color(0xFFE43F83)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(36),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x446C44E9),
                  blurRadius: 34,
                  offset: Offset(0, 16),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -44,
                  top: -54,
                  child: Icon(Icons.album_rounded,
                      size: 210, color: Colors.white.withValues(alpha: .1)),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .16),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(Icons.library_music_rounded,
                          color: Colors.white, size: 32),
                    ),
                    const SizedBox(height: 72),
                    Text(
                      context.l10n.emptyLibraryTitle,
                      style:
                          Theme.of(context).textTheme.headlineMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                height: 1.05,
                              ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.l10n.emptyLibraryBody,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.white.withValues(alpha: .82),
                            height: 1.45,
                          ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF321B62),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 16),
                      ),
                      onPressed: importing
                          ? null
                          : () => showMusicImportSheet(context),
                      icon: importing
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.add_rounded),
                      label: Text(importing
                          ? context.l10n.importing
                          : context.l10n.addMyMusic),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 190),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.history_toggle_off_rounded,
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                context.l10n.emptyHistoryTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.emptyHistoryBody,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
}

class _EmptyPlaylists extends StatelessWidget {
  const _EmptyPlaylists({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 32, 32, 180),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.queue_music_rounded,
                  size: 72, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 18),
              Text(context.l10n.emptyPlaylistsTitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                context.l10n.emptyPlaylistsBody,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add_rounded),
                label: Text(context.l10n.createPlaylist),
              ),
            ],
          ),
        ),
      );
}

class _EmptyPlaylist extends StatelessWidget {
  const _EmptyPlaylist({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.music_note_rounded, size: 64),
              const SizedBox(height: 16),
              Text(context.l10n.emptyPlaylist,
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.playlist_add_rounded),
                label: Text(context.l10n.addTracks),
              ),
            ],
          ),
        ),
      );
}

class _NoResults extends StatelessWidget {
  const _NoResults({this.query, this.icon, this.title, this.hint});
  final String? query;
  final IconData? icon;
  final String? title;
  final String? hint;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 32, 32, 180),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon ?? Icons.search_off_rounded,
                  size: 64, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                  title ??
                      (query == null
                          ? context.l10n.noResults
                          : context.l10n.noResultsFor(query!)),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(
                hint ?? context.l10n.noResultsHint,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
}

/// Multi-selection shared by the library lists. Tiles outside a
/// [LibraryScreen] (collections, playlists) have no scope and open their
/// options menu on long press instead.
class _TrackSelection extends ChangeNotifier {
  final Set<String> _ids = {};

  bool get active => _ids.isNotEmpty;
  int get count => _ids.length;
  Iterable<String> get ids => _ids;
  bool contains(String id) => _ids.contains(id);

  void toggle(String id) {
    if (!_ids.remove(id)) _ids.add(id);
    notifyListeners();
  }

  void selectAll(Iterable<String> ids) {
    _ids.addAll(ids);
    notifyListeners();
  }

  void clear() {
    if (_ids.isEmpty) return;
    _ids.clear();
    notifyListeners();
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({required this.visible});
  final List<MusicTrack> visible;

  @override
  Widget build(BuildContext context) {
    final selection = context.watch<_TrackSelection>();
    final colors = Theme.of(context).colorScheme;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, animation) => SizeTransition(
        sizeFactor: animation,
        axisAlignment: -1,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: !selection.active
          ? const SizedBox.shrink()
          : Material(
              key: const ValueKey('selection'),
              color: colors.primaryContainer,
              elevation: 6,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: context.l10n.clearSelection,
                      onPressed: selection.clear,
                      icon: const Icon(Icons.close_rounded),
                    ),
                    Expanded(
                      child: Text(
                        context.l10n.selectedCount(selection.count),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: context.l10n.playNext,
                      onPressed: () => _run(context, (tracks) async {
                        final messenger = ScaffoldMessenger.of(context);
                        final message = context.l10n.playingNext;
                        await context
                            .read<PlayerProvider>()
                            .playNextAll(tracks);
                        messenger
                            .showSnackBar(SnackBar(content: Text(message)));
                        return true;
                      }),
                      icon: const Icon(Icons.playlist_play_rounded),
                    ),
                    IconButton(
                      tooltip: context.l10n.addToQueue,
                      onPressed: () => _run(context, (tracks) async {
                        final messenger = ScaffoldMessenger.of(context);
                        final message =
                            context.l10n.addedToQueue(tracks.length);
                        await context
                            .read<PlayerProvider>()
                            .addAllToQueue(tracks);
                        messenger
                            .showSnackBar(SnackBar(content: Text(message)));
                        return true;
                      }),
                      icon: const Icon(Icons.queue_music_rounded),
                    ),
                    IconButton(
                      tooltip: context.l10n.addToPlaylist,
                      onPressed: () => _run(
                        context,
                        (tracks) => showAddToPlaylistSheet(context, tracks),
                      ),
                      icon: const Icon(Icons.playlist_add_rounded),
                    ),
                    PopupMenuButton<String>(
                      tooltip: context.l10n.moreActions,
                      onSelected: (action) => action == 'all'
                          ? selection
                              .selectAll(visible.map((track) => track.id))
                          : _run(
                              context,
                              (tracks) => confirmDeleteTracks(context, tracks),
                            ),
                      itemBuilder: (_) => [
                        if (visible
                            .any((track) => !selection.contains(track.id)))
                          PopupMenuItem(
                            value: 'all',
                            child: Text(context.l10n.selectAll),
                          ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(context.l10n.deleteFromPhone),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  /// Runs [action] on the selected tracks and leaves selection mode only
  /// once the action completed, so a cancelled dialog keeps the selection.
  Future<void> _run(
    BuildContext context,
    Future<bool> Function(List<MusicTrack> tracks) action,
  ) async {
    final selection = context.read<_TrackSelection>();
    final tracks =
        context.read<LibraryProvider>().tracksByIds(selection.ids.toList());
    if (tracks.isEmpty) return selection.clear();
    if (await action(tracks)) selection.clear();
  }
}

class _TrackTile extends StatefulWidget {
  const _TrackTile({
    required this.track,
    required this.queue,
    this.playlistId,
  });
  final MusicTrack track;
  final List<MusicTrack> queue;
  final String? playlistId;

  @override
  State<_TrackTile> createState() => _TrackTileState();
}

class _TrackTileState extends State<_TrackTile> {
  final _menuKey = GlobalKey<PopupMenuButtonState<String>>();

  /// Inside a playlist, starting a track also opens Now Playing.
  void _play(BuildContext context) {
    final library = context.read<LibraryProvider>();
    // A search that led to playback is worth suggesting again.
    if (library.query.trim().isNotEmpty) library.rememberSearch(library.query);
    playWithPositionCheck(context, widget.track, widget.queue);
    if (widget.playlistId != null) HomeScreen.openNowPlaying(context);
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final selection = context.watch<_TrackSelection?>();
    final selected = selection?.contains(track.id) ?? false;
    final current = context.select<PlayerProvider?, bool>(
      (player) => player?.current?.id == track.id,
    );
    final colors = Theme.of(context).colorScheme;
    final tile = Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: selected
            ? colors.primaryContainer.withValues(alpha: .8)
            : colors.surfaceContainer.withValues(alpha: .48),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => selection?.active ?? false
              ? selection!.toggle(track.id)
              : _play(context),
          onLongPress: () => selection != null
              ? selection.toggle(track.id)
              : _menuKey.currentState?.showButtonMenu(),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Stack(
                  children: [
                    TrackArtwork(
                      track: track,
                      size: 58,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    if (selected)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: .72),
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: Icon(Icons.check_rounded,
                              color: colors.onPrimary, size: 30),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final title = Row(
                        children: [
                          if (current) ...[
                            Icon(Icons.graphic_eq_rounded,
                                size: 16, color: colors.primary),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: current ? colors.primary : null,
                                )),
                          ),
                        ],
                      );
                      final detail = Theme.of(context).textTheme.bodySmall;
                      // Wide rows lay title, artist and album out as columns
                      // instead of stretching one "artist • album" line.
                      if (constraints.maxWidth >= 620) {
                        return Row(
                          children: [
                            Expanded(flex: 5, child: title),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 3,
                              child: Text(context.l10n.metadata(track.artist),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: detail),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 3,
                              child: Text(context.l10n.metadata(track.album),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: detail),
                            ),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          title,
                          const SizedBox(height: 3),
                          Text(
                              '${context.l10n.metadata(track.artist)}  •  '
                              '${context.l10n.metadata(track.album)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: detail),
                          if (track.isAudiobook && track.progress != null) ...[
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: track.progress,
                              minHeight: 4,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                // On a phone the title needs that width more than the length.
                if (track.durationMs != null &&
                    MediaQuery.sizeOf(context).width >= 600)
                  Text(
                    _duration(track.durationMs!),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: track.favorite
                      ? context.l10n.removeFavorite
                      : context.l10n.addFavorite,
                  onPressed: () =>
                      context.read<LibraryProvider>().toggleFavorite(track.id),
                  icon: Icon(track.favorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded),
                ),
                PopupMenuButton<String>(
                  key: _menuKey,
                  style: IconButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                  tooltip: context.l10n.trackOptions,
                  onSelected: (action) => _onAction(context, action),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'next',
                      child: Text(context.l10n.playNext),
                    ),
                    PopupMenuItem(
                      value: 'queue',
                      child: Text(context.l10n.addToQueue),
                    ),
                    if (widget.playlistId == null)
                      PopupMenuItem(
                        value: 'add',
                        child: Text(context.l10n.addToPlaylist),
                      )
                    else
                      PopupMenuItem(
                        value: 'remove',
                        child: Text(context.l10n.removeFromPlaylist),
                      ),
                    if (track.album != MusicTrack.unknownAlbum)
                      PopupMenuItem(
                        value: 'album',
                        child: Text(context.l10n.goToAlbum),
                      ),
                    if (track.artist != MusicTrack.unknownArtist)
                      PopupMenuItem(
                        value: 'artist',
                        child: Text(context.l10n.goToArtist),
                      ),
                    // The phone's own files are only listed, never deleted.
                    if (track.source != MusicSource.deviceMedia)
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(context.l10n.deleteFromPhone),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final playlistId = widget.playlistId;
    if (playlistId == null) return tile;
    // Swiping a playlist row removes it, with an undo in the snack bar.
    return Dismissible(
      key: ValueKey('playlist-$playlistId-${track.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(22),
        ),
        child:
            Icon(Icons.playlist_remove_rounded, color: colors.onErrorContainer),
      ),
      onDismissed: (_) {
        HapticFeedback.mediumImpact();
        removeFromPlaylist(context, playlistId, track);
      },
      child: tile,
    );
  }

  Future<void> _onAction(BuildContext context, String action) async {
    final track = widget.track;
    if (action == 'next') {
      await context.read<PlayerProvider>().playNext(track);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.playingNext)),
        );
      }
    } else if (action == 'queue') {
      await context.read<PlayerProvider>().addToQueue(track);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.addedToQueue(1))),
        );
      }
    } else if (action == 'add') {
      await showAddToPlaylistSheet(context, [track]);
    } else if (action == 'remove') {
      await removeFromPlaylist(context, widget.playlistId!, track);
    } else if (action == 'album') {
      final tracks = context
          .read<LibraryProvider>()
          .allTracks
          .where((item) => item.album == track.album)
          .toList()
        ..sort(albumOrder);
      _openCollection(context, track.album, tracks);
    } else if (action == 'artist') {
      showArtistTracks(context, track.artist);
    } else if (action == 'delete') {
      await confirmDeleteTracks(context, [track]);
    }
  }
}

Future<void> removeFromPlaylist(
  BuildContext context,
  String playlistId,
  MusicTrack track,
) async {
  final library = context.read<LibraryProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final position = await library.removeTrackFromPlaylist(playlistId, track.id);
  if (position == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(l10n.removedFromPlaylist),
      action: SnackBarAction(
        label: l10n.undo,
        onPressed: () =>
            library.restoreTrackToPlaylist(playlistId, track.id, position),
      ),
    ));
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.detail, this.action});
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -.4,
                        )),
                if (detail != null)
                  Text(detail!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      );
}

class _StaggeredEntry extends StatelessWidget {
  const _StaggeredEntry({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Only the first screenful animates in. Rows built while scrolling would
    // otherwise each fade in through an offscreen layer, costing raster time
    // on every frame of a fling.
    final position = Scrollable.maybeOf(context)?.position;
    if (index > 12 ||
        (position != null && position.hasPixels && position.pixels > 0)) {
      return child;
    }
    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: 260 + math.min(index, 5) * 45),
      tween: Tween(begin: 0, end: 1),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

String _sortLabel(AppLocalizations l10n, TrackSort sort) => switch (sort) {
      TrackSort.title => l10n.sortTitle,
      TrackSort.artist => l10n.sortArtist,
      TrackSort.album => l10n.sortAlbum,
      TrackSort.recent => l10n.sortRecent,
    };

String _duration(int milliseconds) {
  final value = Duration(milliseconds: milliseconds);
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '${value.inMinutes}:$seconds';
}

Future<void> createPlaylistDialog(BuildContext context) async {
  final name = await _askForName(context, title: context.l10n.newPlaylist);
  if (name == null || !context.mounted) return;
  await context.read<LibraryProvider>().createPlaylist(name);
}

Future<void> editPlaylistDialog(
  BuildContext context,
  MusicPlaylist playlist,
) async {
  final details = await showDialog<({String name, String description})>(
    context: context,
    builder: (_) => _PlaylistDetailsDialog(playlist: playlist),
  );
  if (details == null || !context.mounted) return;
  await context.read<LibraryProvider>().updatePlaylistDetails(
        playlist.id,
        name: details.name,
        description: details.description,
      );
}

class _PlaylistDetailsDialog extends StatefulWidget {
  const _PlaylistDetailsDialog({required this.playlist});
  final MusicPlaylist playlist;

  @override
  State<_PlaylistDetailsDialog> createState() => _PlaylistDetailsDialogState();
}

class _PlaylistDetailsDialogState extends State<_PlaylistDetailsDialog> {
  late final _name = TextEditingController(text: widget.playlist.name);
  late final _description =
      TextEditingController(text: widget.playlist.description);

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      (name: name, description: _description.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.l10n.editPlaylist),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: context.l10n.name),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 4,
              maxLength: 300,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: context.l10n.description),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: _submit,
            child: Text(context.l10n.save),
          ),
        ],
      );
}

Future<String?> _askForName(
  BuildContext context, {
  required String title,
  String initialValue = '',
}) async {
  var currentValue = initialValue;
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: TextFormField(
        initialValue: initialValue,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: context.l10n.name),
        onChanged: (value) => currentValue = value,
        onFieldSubmitted: (value) {
          if (value.trim().isNotEmpty) {
            Navigator.pop(dialogContext, value.trim());
          }
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            final name = currentValue.trim();
            if (name.isNotEmpty) Navigator.pop(dialogContext, name);
          },
          child: Text(context.l10n.save),
        ),
      ],
    ),
  );
}

Future<void> confirmDeleteDownloads(BuildContext context) async {
  final library = context.read<LibraryProvider>();
  final downloads = library.downloadedTracks;
  final unknown = library.unknownSourceTracks;
  var includeUnknown = false;
  if (unknown.isNotEmpty) {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.legacyTracksTitle),
        content: Text(context.l10n.legacyTracksBody(unknown.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.l10n.cancel),
          ),
          if (downloads.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'known'),
              child: Text(context.l10n.identifiedDownloads),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'all'),
            child: Text(context.l10n.includeLegacy),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    includeUnknown = choice == 'all';
  }
  await confirmDeleteTracks(
    context,
    [...downloads, if (includeUnknown) ...unknown],
    bulk: true,
    includeLegacy: includeUnknown,
  );
}

Future<bool> confirmDeleteTracks(
  BuildContext context,
  Iterable<MusicTrack> tracks, {
  bool bulk = false,
  bool includeLegacy = false,
}) async {
  final library = context.read<LibraryProvider>();
  if (library.isDeleting || library.isImporting) return false;
  final ids = tracks.map((track) => track.id).toSet();
  if (ids.isEmpty) return false;
  final count = ids.length;
  final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(bulk
              ? context.l10n.deleteDownloadsTitle
              : context.l10n.deleteTracksTitle(count)),
          content: Text(bulk
              ? '${context.l10n.deleteDownloadsBody(count)} '
                  '${includeLegacy ? context.l10n.deleteIncludesLegacy : context.l10n.deleteKeepsLocal}'
              : context.l10n.deleteTracksBody(count)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.l10n.delete),
            ),
          ],
        ),
      ) ??
      false;
  if (!confirmed || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  try {
    await context.read<PlayerProvider>().removeTracksByIds(ids);
    final removed = await library.deleteTracks(ids);
    messenger.showSnackBar(SnackBar(
      content: Text(l10n.deletedCount(removed)),
    ));
    return true;
  } catch (_) {
    messenger.showSnackBar(SnackBar(
      content: Text(l10n.deleteFailed),
    ));
    return false;
  }
}

Future<bool> confirmDeletePlaylist(BuildContext context, String name) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.deletePlaylistTitle),
        content: Text(context.l10n.deletePlaylistBody(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    ) ??
    false;

/// Lets the user pick a playlist for [tracks], creating the first one if
/// none exists. Also used by the now playing screen.
Future<bool> showAddToPlaylistSheet(
  BuildContext context,
  List<MusicTrack> tracks,
) async {
  if (tracks.isEmpty) return false;
  final library = context.read<LibraryProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final ids = tracks.map((track) => track.id).toList();
  Future<void> addTo(MusicPlaylist playlist) async {
    final added = await library.addTracksToPlaylist(playlist.id, ids);
    if (tracks.length > 1) {
      messenger.showSnackBar(SnackBar(
        content: Text(l10n.addedToPlaylist(added, playlist.name)),
      ));
    }
  }

  if (library.playlists.isEmpty) {
    final name = await _askForName(context, title: context.l10n.newPlaylist);
    if (name == null || !context.mounted) return false;
    final playlist = await library.createPlaylist(name);
    if (playlist == null) return false;
    await addTo(playlist);
    return true;
  }
  if (!context.mounted) return false;
  final added = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * .72,
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                  tracks.length == 1
                      ? l10n.addTrackTitle(tracks.single.title)
                      : l10n.addTracksTitle(l10n.trackCount(tracks.length)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(sheetContext).textTheme.titleLarge),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    leading: const Icon(Icons.add_rounded),
                    title: Text(l10n.newPlaylist),
                    onTap: () async {
                      final name = await _askForName(sheetContext,
                          title: l10n.newPlaylist);
                      if (name == null || !sheetContext.mounted) return;
                      final playlist = await library.createPlaylist(name);
                      if (playlist == null) return;
                      await addTo(playlist);
                      if (sheetContext.mounted) {
                        Navigator.pop(sheetContext, true);
                      }
                    },
                  ),
                  for (final playlist in library.playlists)
                    Builder(builder: (_) {
                      final complete = ids.every(playlist.trackIds.contains);
                      return ListTile(
                        leading: const Icon(Icons.queue_music_rounded),
                        title: Text(playlist.name),
                        trailing:
                            complete ? const Icon(Icons.check_rounded) : null,
                        enabled: !complete,
                        onTap: () async {
                          await addTo(playlist);
                          if (sheetContext.mounted) {
                            Navigator.pop(sheetContext, true);
                          }
                        },
                      );
                    }),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    ),
  );
  return added ?? false;
}

Future<void> selectPlaylistTracks(
  BuildContext context,
  MusicPlaylist playlist,
) async {
  final library = context.read<LibraryProvider>();
  final picker = _TrackPickerScreen(playlist: playlist);
  // A desktop window keeps its shell around the picker.
  final picked = context.read<DesktopNavigator?>() != null
      ? showDialog<List<String>>(
          context: context,
          builder: (_) => Dialog(
            clipBehavior: Clip.antiAlias,
            child: SizedBox(width: 720, height: 680, child: picker),
          ),
        )
      : Navigator.of(context).push<List<String>>(
          MaterialPageRoute(fullscreenDialog: true, builder: (_) => picker),
        );
  final result = await picked;
  if (result == null || !context.mounted) return;
  final before = playlist.trackIds.toSet();
  final after = result.toSet();
  // New tracks join the end in the order they were ticked.
  for (final trackId in result.where((id) => !before.contains(id))) {
    await library.addTrackToPlaylist(playlist.id, trackId);
  }
  for (final trackId in before.difference(after)) {
    await library.removeTrackFromPlaylist(playlist.id, trackId);
  }
}

/// Picks a playlist's tracks among the whole library: a search, artwork and
/// an album view where one tick takes a whole album. The old dialog was a
/// bare checklist, unusable past a few dozen tracks.
class _TrackPickerScreen extends StatefulWidget {
  const _TrackPickerScreen({required this.playlist});
  final MusicPlaylist playlist;

  @override
  State<_TrackPickerScreen> createState() => _TrackPickerScreenState();
}

class _TrackPickerScreenState extends State<_TrackPickerScreen> {
  late final List<String> _selected = [...widget.playlist.trackIds];
  final _search = TextEditingController();
  bool _byAlbum = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(Iterable<String> ids, bool select) => setState(() {
        for (final id in ids) {
          _selected.remove(id);
          if (select) _selected.add(id);
        }
      });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final query = _search.text.trim();
    final tracks = LibraryProvider.sortTracks(
      context.watch<LibraryProvider>().allTracks.where((track) =>
          query.isEmpty ||
          LibraryProvider.matchesQuery(track.title, query) ||
          LibraryProvider.matchesQuery(track.artist, query) ||
          LibraryProvider.matchesQuery(track.album, query)),
      TrackSort.title,
    );
    final selected = _selected.toSet();
    final albums = <String, List<MusicTrack>>{};
    if (_byAlbum) {
      for (final track in tracks) {
        albums.putIfAbsent(track.album, () => []).add(track);
      }
      for (final group in albums.values) {
        group.sort(albumOrder);
      }
    }
    final albumEntries = albums.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    final added = selected.difference(widget.playlist.trackIds.toSet()).length;
    return Scaffold(
      appBar: AppBar(
        // Two lines: beside the button "Add to “…”" kept only its first
        // letters of the playlist name.
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.pickerHeading,
                style: Theme.of(context).textTheme.labelMedium),
            Text(
              widget.playlist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _selected),
              child: Text(added > 0 ? l10n.pickerAdd(added) : l10n.save),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SearchBar(
              controller: _search,
              elevation: const WidgetStatePropertyAll(0),
              hintText: l10n.pickerSearch,
              leading: const Icon(Icons.search_rounded),
              trailing: [
                if (query.isNotEmpty)
                  IconButton(
                    tooltip: l10n.clearSearch,
                    onPressed: () => setState(_search.clear),
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
              onChanged: (_) => setState(() {}),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, label: Text(l10n.modeTracks)),
                    ButtonSegment(value: true, label: Text(l10n.modeAlbums)),
                  ],
                  selected: {_byAlbum},
                  onSelectionChanged: (value) =>
                      setState(() => _byAlbum = value.single),
                ),
                const Spacer(),
                Text(
                  l10n.pickerSelected(selected.length),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
          ),
          Expanded(
            child: tracks.isEmpty
                ? _NoResults(query: query.isEmpty ? null : query)
                : _byAlbum
                    ? ListView(
                        children: [
                          for (final entry in albumEntries)
                            _albumTile(context, entry.key, entry.value,
                                selected),
                        ],
                      )
                    : ListView.builder(
                        itemCount: tracks.length,
                        itemBuilder: (context, index) =>
                            _trackTile(context, tracks[index], selected),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _trackTile(
    BuildContext context,
    MusicTrack track,
    Set<String> selected,
  ) =>
      CheckboxListTile(
        value: selected.contains(track.id),
        secondary: TrackArtwork(
          track: track,
          size: 44,
          borderRadius: BorderRadius.circular(12),
        ),
        title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${context.l10n.metadata(track.artist)} • '
          '${context.l10n.metadata(track.album)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onChanged: (value) => _toggle([track.id], value == true),
      );

  Widget _albumTile(
    BuildContext context,
    String album,
    List<MusicTrack> tracks,
    Set<String> selected,
  ) {
    final count = tracks.where((track) => selected.contains(track.id)).length;
    final artists = tracks.map((track) => track.artist).toSet();
    return ExpansionTile(
      leading: TrackArtwork(
        track: tracks.first,
        size: 44,
        borderRadius: BorderRadius.circular(12),
      ),
      title: Text(context.l10n.metadata(album),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${artists.length == 1 ? context.l10n.metadata(artists.single) : context.l10n.variousArtists}'
        ' · ${context.l10n.trackCount(tracks.length)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      // One tick takes or leaves the whole album; expand to pick tracks.
      trailing: Checkbox(
        tristate: true,
        value: count == 0
            ? false
            : count == tracks.length
                ? true
                : null,
        onChanged: (_) => _toggle(
          tracks.map((track) => track.id),
          count != tracks.length,
        ),
      ),
      children: [
        for (final track in tracks) _trackTile(context, track, selected),
      ],
    );
  }
}

/// [MiniPlayer] for pages pushed over the tabs; opening it returns to them.
class _PageMiniPlayer extends StatelessWidget {
  const _PageMiniPlayer();

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: MiniPlayer(onOpen: () => HomeScreen.openNowPlaying(context)),
        ),
      );
}
