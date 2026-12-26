import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/library_index.dart';
import '../../models/music_playlist.dart';
import '../../models/music_track.dart';
import '../../providers/library_provider.dart';
import '../../providers/server_library.dart';
import '../../providers/server_provider.dart';
import '../../widgets/import_music_sheet.dart';
import '../library_screen.dart';
import 'desktop_navigation.dart';
import 'desktop_theme.dart';
import 'desktop_widgets.dart';

enum _Shelf { playlists, albums, artists, audiobooks }

/// The library, always at hand: favorites and all tracks first, then the
/// playlists, albums, artists or audiobooks. Playlists accept dropped tracks.
class DesktopSidebar extends StatefulWidget {
  const DesktopSidebar({
    super.key,
    required this.expanded,
    required this.canExpand,
  });

  final bool expanded;

  /// False when the window is too narrow for more than the covers.
  final bool canExpand;

  @override
  State<DesktopSidebar> createState() => _DesktopSidebarState();
}

class _DesktopSidebarState extends State<DesktopSidebar> {
  _Shelf _shelf = _Shelf.playlists;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final library = context.watch<LibraryProvider>();
    final index = LibraryIndex.of(library);
    final navigator = context.watch<DesktopNavigator>();
    final expanded = widget.expanded;

    Widget group(
      DesktopView view,
      String name,
      List<MusicTrack> tracks,
      String kind, {
      bool circular = false,
    }) =>
        _Entry(
          page: DesktopPage(view, name),
          current: navigator.page,
          expanded: expanded,
          title: l10n.metadata(name),
          subtitle: '$kind · ${l10n.trackCount(tracks.length)}',
          tracks: tracks,
          cover: CollectionCover(tracks: tracks, size: 44, circular: circular),
        );

    final int count;
    final Widget Function(int) build;
    switch (_shelf) {
      case _Shelf.playlists:
        final playlists = library.playlists;
        count = playlists.length;
        build = (i) => _PlaylistEntry(
              playlist: playlists[i],
              current: navigator.page,
              expanded: expanded,
            );
      case _Shelf.albums:
        final names = index.albums.keys.toList();
        count = names.length;
        build = (i) => group(DesktopView.album, names[i],
            index.albums[names[i]]!, l10n.kindAlbum);
      case _Shelf.artists:
        final names = index.artists.keys.toList();
        count = names.length;
        build = (i) => group(DesktopView.artist, names[i],
            index.artists[names[i]]!, l10n.kindArtist,
            circular: true);
      case _Shelf.audiobooks:
        count = index.books.length;
        build = (i) {
          final book = index.books[i];
          return _Entry(
            page: DesktopPage(DesktopView.audiobook, LibraryIndex.bookId(book)),
            current: navigator.page,
            expanded: expanded,
            title: book.title,
            subtitle: l10n.metadata(book.author),
            tracks: book.chapters,
            cover: CollectionCover(tracks: book.chapters, size: 44),
          );
        };
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, library, navigator),
        if (expanded) _shelves(context, index),
        Expanded(
          child: CustomScrollView(
            // Each list keeps its own position.
            key: PageStorageKey('desktop-sidebar-${_shelf.name}'),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                sliver: SliverList.list(children: [
                  _Entry(
                    page: const DesktopPage(DesktopView.favorites),
                    current: navigator.page,
                    expanded: expanded,
                    title: l10n.favorites,
                    subtitle: l10n.trackCount(index.favorites.length),
                    tracks: index.favorites,
                    cover: const FavoritesCover(size: 44),
                  ),
                  _Entry(
                    page: const DesktopPage(DesktopView.tracks),
                    current: navigator.page,
                    expanded: expanded,
                    title: l10n.allTracks,
                    subtitle: l10n.trackCount(index.tracks.length),
                    tracks: index.tracks,
                    cover: const CollectionCover(
                      tracks: [],
                      size: 44,
                      seed: 'a',
                      icon: Icons.music_note_rounded,
                    ),
                  ),
                ]),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                sliver: SliverList.builder(
                  itemCount: count,
                  itemBuilder: (_, i) => build(i),
                ),
              ),
              if (count == 0 && expanded)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                    child: Text(
                      _shelf == _Shelf.audiobooks
                          ? l10n.audiobooksEmpty
                          : _shelf == _Shelf.playlists
                              ? l10n.sidebarNoPlaylists
                              : l10n.collectionGone,
                      style: TextStyle(
                        fontSize: 13,
                        color: DesktopColors.of(context).muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (library.isImporting)
          _Working(progress: library.importProgress)
        else if (context
            .select<ServerLibrary, bool>((server) => server.refreshing))
          _Working(label: l10n.serverRefreshing),
      ],
    );
  }

  Widget _header(
    BuildContext context,
    LibraryProvider library,
    DesktopNavigator navigator,
  ) {
    final l10n = context.l10n;
    final colors = DesktopColors.of(context);
    final toggle = IconButton(
      tooltip: widget.expanded ? l10n.libraryCollapse : l10n.libraryExpand,
      onPressed: widget.canExpand ? navigator.toggleSidebar : null,
      color: colors.muted,
      icon: Icon(widget.expanded
          ? Icons.view_sidebar_rounded
          : Icons.view_sidebar_outlined),
    );
    final busy = library.isImporting || library.isDeleting;
    final add = PopupMenuButton<VoidCallback>(
      tooltip: l10n.libraryAdd,
      icon: Icon(Icons.add_rounded, color: colors.muted),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => createPlaylistDialog(context),
          child: _MenuLabel(Icons.queue_music_rounded, l10n.newPlaylist),
        ),
        if (context.read<ServerProvider>().profiles.isNotEmpty)
          PopupMenuItem(
            value: () => _refreshServers(context),
            child: _MenuLabel(Icons.cloud_sync_outlined, l10n.serverRefresh),
          ),
        PopupMenuItem(
          value: () => showMusicImportSheet(context),
          enabled: !busy,
          child: _MenuLabel(Icons.file_download_outlined, l10n.importTracks),
        ),
        if (library.trackCount > 0) ...[
          const PopupMenuDivider(),
          PopupMenuItem(
            value: () => confirmDeleteDownloads(context),
            enabled: !busy,
            child: _MenuLabel(
                Icons.delete_sweep_outlined, l10n.deleteDownloadsMenu),
          ),
        ],
      ],
    );
    if (!widget.expanded) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: [toggle, add]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
      child: Row(children: [
        Expanded(
          child: Text(
            l10n.navLibrary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: displayStyle(20),
          ),
        ),
        add,
        toggle,
      ]),
    );
  }

  Widget _shelves(BuildContext context, LibraryIndex index) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      // Wrapped rather than scrolled: a mouse cannot swipe a row of chips.
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final shelf in _Shelf.values)
          if (shelf != _Shelf.audiobooks || index.books.isNotEmpty)
            DesktopChip(
              label: switch (shelf) {
                _Shelf.playlists => l10n.modePlaylists,
                _Shelf.albums => l10n.modeAlbums,
                _Shelf.artists => l10n.modeArtists,
                _Shelf.audiobooks => l10n.modeAudiobooks,
              },
              selected: _shelf == shelf,
              onTap: () => setState(() => _shelf = shelf),
            ),
      ]),
    );
  }
}

Future<void> _refreshServers(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.l10n.serverRefreshFailed;
  if (!await context.read<ServerLibrary>().refresh()) {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 18, color: DesktopColors.of(context).muted),
        const SizedBox(width: 12),
        Flexible(child: Text(label, style: const TextStyle(fontSize: 14))),
      ]);
}

class _PlaylistEntry extends StatelessWidget {
  const _PlaylistEntry({
    required this.playlist,
    required this.current,
    required this.expanded,
  });
  final MusicPlaylist playlist;
  final DesktopPage current;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final library = context.read<LibraryProvider>();
    final tracks = library.tracksForPlaylist(playlist);
    return DragTarget<List<MusicTrack>>(
      onAcceptWithDetails: (details) async {
        final messenger = ScaffoldMessenger.of(context);
        final added = await library.addTracksToPlaylist(
            playlist.id, [for (final track in details.data) track.id]);
        messenger.showSnackBar(SnackBar(
            content: Text(l10n.addedToPlaylist(added, playlist.name))));
      },
      builder: (context, candidates, _) => _Entry(
        page: DesktopPage(DesktopView.playlist, playlist.id),
        current: current,
        expanded: expanded,
        highlighted: candidates.isNotEmpty,
        title: playlist.name,
        subtitle: '${l10n.kindPlaylist} · ${l10n.trackCount(tracks.length)}',
        tracks: tracks,
        cover: CollectionCover(
          tracks: tracks,
          size: 44,
          mosaic: true,
          seed: playlist.name,
        ),
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.page,
    required this.current,
    required this.expanded,
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.cover,
    this.highlighted = false,
  });

  final DesktopPage page;
  final DesktopPage current;
  final bool expanded;
  final bool highlighted;
  final String title;
  final String subtitle;
  final List<MusicTrack> tracks;
  final Widget cover;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final state = playbackOf(context, tracks);
    final selected = page == current;
    final tile = Semantics(
      selected: selected,
      child: Material(
        color: selected ? colors.selected : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: highlighted
              ? BorderSide(color: colors.accent, width: 2)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: colors.hover,
          onTap: () => context.read<DesktopNavigator>().go(page),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: !expanded
                ? Center(child: cover)
                : Row(children: [
                    cover,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color:
                                  state.current ? colors.accent : colors.text,
                            ),
                          ),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                    if (state.playing)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(Icons.volume_up_rounded,
                            size: 16, color: colors.accent),
                      ),
                  ]),
          ),
        ),
      ),
    );
    return expanded ? tile : Tooltip(message: title, child: tile);
  }
}

/// A filter or destination pill.
class DesktopChip extends StatelessWidget {
  const DesktopChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.accent : colors.fill,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          hoverColor: selected ? Colors.transparent : colors.hover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                height: 1.3,
                color: selected ? colors.onAccent : colors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Working extends StatelessWidget {
  const _Working({this.progress, this.label});
  final String? label;
  final ({int completed, int total})? progress;

  @override
  Widget build(BuildContext context) {
    final value = progress;
    final known = value != null && value.total > 0;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            known
                ? context.l10n.importProgress(value.completed, value.total)
                : label ?? context.l10n.importing,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: known ? value.completed / value.total : null,
            minHeight: 3,
            borderRadius: BorderRadius.circular(2),
          ),
        ],
      ),
    );
  }
}
