import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/audiobook.dart';
import '../../models/library_index.dart';
import '../../models/music_playlist.dart';
import '../../models/music_track.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/server_library.dart';
import '../../providers/server_provider.dart';
import '../../widgets/artwork_scheme.dart';
import '../../widgets/import_music_sheet.dart';
import '../../widgets/loading_ring.dart';
import '../library_screen.dart';
import '../servers_screen.dart';
import '../settings_screen.dart';
import 'desktop_ambience.dart';
import 'desktop_navigation.dart';
import 'desktop_player_bar.dart' show pageOf;
import 'desktop_sidebar.dart';
import 'desktop_theme.dart';
import 'desktop_track_table.dart';
import 'desktop_widgets.dart';

const _gutter = 24.0;

/// The page the navigator points at.
class DesktopPageView extends StatelessWidget {
  const DesktopPageView({super.key, required this.page});
  final DesktopPage page;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    switch (page.view) {
      case DesktopView.servers:
        return const _Readable(maxWidth: 1000, child: ServersScreen());
      case DesktopView.settings:
        return const _Readable(maxWidth: 760, child: SettingsScreen());
      case DesktopView.search:
        return const _SearchPage();
      case DesktopView.home:
        return const _HomePage();
      default:
    }
    final library = context.watch<LibraryProvider>();
    final index = LibraryIndex.of(library);
    switch (page.view) {
      case DesktopView.albums ||
            DesktopView.artists ||
            DesktopView.genres ||
            DesktopView.playlists ||
            DesktopView.audiobooks:
        return _GridPage(page: page);
      case DesktopView.tracks:
        return _CollectionPage(
          page: page,
          title: l10n.allTracks,
          tracks: index.tracks,
          cover: (size) => CollectionCover(
            tracks: const [],
            size: size,
            seed: 'a',
            icon: Icons.music_note_rounded,
          ),
        );
      case DesktopView.favorites:
        return _CollectionPage(
          page: page,
          title: l10n.favorites,
          tracks: index.favorites,
          cover: (size) => FavoritesCover(size: size),
          empty: l10n.favoritesEmpty,
        );
      case DesktopView.history:
        return _CollectionPage(
          page: page,
          title: l10n.recentlyPlayed,
          tracks: index.history,
          cover: (size) => CollectionCover(
            tracks: const [],
            size: size,
            seed: 'd',
            icon: Icons.history_rounded,
          ),
          empty: l10n.emptyHistoryBody,
        );
      case DesktopView.album:
        final tracks = index.albums[page.id] ?? const <MusicTrack>[];
        final artists = {for (final track in tracks) track.artist};
        return _CollectionPage(
          page: page,
          kind: l10n.kindAlbum,
          title: l10n.metadata(page.id),
          artist: artists.length == 1 ? artists.single : null,
          detail: artists.length > 1 ? l10n.variousArtists : null,
          tracks: tracks,
          albumNumbers: page.id != MusicTrack.unknownAlbum,
        );
      case DesktopView.artist:
        final tracks = index.artists[page.id] ?? const <MusicTrack>[];
        return _CollectionPage(
          page: page,
          kind: l10n.kindArtist,
          title: l10n.metadata(page.id),
          tracks: tracks,
          circular: true,
          albums: {
            for (final track in tracks)
              if (track.album != MusicTrack.unknownAlbum) track.album,
          }.toList(),
        );
      case DesktopView.genre:
        return _CollectionPage(
          page: page,
          kind: l10n.kindGenre,
          title: l10n.metadata(page.id),
          tracks: index.genres[page.id] ?? const [],
        );
      case DesktopView.playlist:
        final playlist = library.playlists
            .where((playlist) => playlist.id == page.id)
            .firstOrNull;
        if (playlist == null) return _Message(l10n.collectionGone);
        return _CollectionPage(
          page: page,
          kind: l10n.kindPlaylist,
          title: playlist.name,
          description: playlist.description,
          tracks: library.tracksForPlaylist(playlist),
          playlist: playlist,
          empty: l10n.emptyPlaylist,
        );
      case DesktopView.audiobook:
        final book = index.books
            .where((book) => LibraryIndex.bookId(book) == page.id)
            .firstOrNull;
        if (book == null) return _Message(l10n.collectionGone);
        final progress = book.progress;
        return _CollectionPage(
          page: page,
          kind: l10n.kindAudiobook,
          title: book.title,
          detail: [
            l10n.metadata(book.author),
            if (book.finished)
              l10n.audiobookFinished
            else if (progress != null)
              l10n.audiobookProgress((progress * 100).floor()),
          ].join(' · '),
          tracks: book.chapters,
          albumNumbers: true,
          book: book,
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

/// Screens made for phones stay a readable width.
class _Readable extends StatelessWidget {
  const _Readable({required this.maxWidth, required this.child});
  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: DesktopColors.of(context).muted,
                ),
              ),
              if (action != null) ...[const SizedBox(height: 20), action!],
            ]),
          ),
        ),
      );
}

/// The light of a cover on the top of its page, fading into the panel.
class _Wash extends StatelessWidget {
  const _Wash({
    required this.artworkUri,
    required this.seed,
    required this.child,
  });
  final String? artworkUri;
  final String seed;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, Colors.transparent],
              stops: [.25, 1],
            ).createShader,
            child: Stack(fit: StackFit.expand, children: [
              CoverLight(artworkUri: artworkUri, seed: seed),
              ColoredBox(color: DesktopColors.of(context).scrim),
            ]),
          ),
        ),
        child,
      ]);
}

// Cards for each kind of collection, shared by home, search and grids.

Widget _albumCard(BuildContext context, LibraryIndex index, String album) {
  final tracks = index.albums[album]!;
  final artists = {for (final track in tracks) track.artist};
  return CoverCard(
    title: context.l10n.metadata(album),
    subtitle: artists.length == 1
        ? context.l10n.metadata(artists.single)
        : context.l10n.variousArtists,
    tracks: tracks,
    cover: (size) => CollectionCover(tracks: tracks, size: size),
    onOpen: () => context
        .read<DesktopNavigator>()
        .go(DesktopPage(DesktopView.album, album)),
    onPlay: () => context.read<PlayerProvider>().playAll(tracks),
  );
}

Widget _groupCard(
  BuildContext context,
  DesktopView view,
  String name,
  List<MusicTrack> tracks,
) =>
    CoverCard(
      title: context.l10n.metadata(name),
      subtitle: view == DesktopView.artist
          ? context.l10n.kindArtist
          : context.l10n.trackCount(tracks.length),
      tracks: tracks,
      cover: (size) => CollectionCover(
        tracks: tracks,
        size: size,
        circular: view == DesktopView.artist,
        mosaic: view == DesktopView.genre,
      ),
      onOpen: () =>
          context.read<DesktopNavigator>().go(DesktopPage(view, name)),
      onPlay: () => context.read<PlayerProvider>().playAll(tracks),
    );

Widget _playlistCard(BuildContext context, MusicPlaylist playlist) {
  final tracks = context.read<LibraryProvider>().tracksForPlaylist(playlist);
  return CoverCard(
    title: playlist.name,
    subtitle: playlist.description.isNotEmpty
        ? playlist.description
        : context.l10n.trackCount(tracks.length),
    tracks: tracks,
    cover: (size) => CollectionCover(
      tracks: tracks,
      size: size,
      mosaic: true,
      seed: playlist.name,
    ),
    onOpen: () => context
        .read<DesktopNavigator>()
        .go(DesktopPage(DesktopView.playlist, playlist.id)),
    onPlay: () => context.read<PlayerProvider>().playAll(tracks),
  );
}

Widget _bookCard(BuildContext context, Audiobook book) {
  final progress = book.progress;
  return CoverCard(
    title: book.title,
    subtitle: [
      context.l10n.metadata(book.author),
      if (book.finished)
        context.l10n.audiobookFinished
      else if (progress != null)
        '${(progress * 100).floor()} %',
    ].join(' · '),
    tracks: book.chapters,
    cover: (size) => CollectionCover(tracks: book.chapters, size: size),
    onOpen: () => context
        .read<DesktopNavigator>()
        .go(DesktopPage(DesktopView.audiobook, LibraryIndex.bookId(book))),
    onPlay: () => resumeAudiobook(context, book),
  );
}

int _columnsFor(double width) => (width / 180).floor().clamp(2, 10);

/// One row of cards, as many as fit; the rest is behind "show all".
class _CardShelf extends StatelessWidget {
  const _CardShelf({
    required this.title,
    required this.count,
    required this.builder,
    this.onShowAll,
  });
  final String title;
  final int count;
  final Widget Function(BuildContext context, int index) builder;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(_gutter - 12, 20, _gutter - 12, 0),
        child: LayoutBuilder(builder: (context, constraints) {
          final columns = _columnsFor(constraints.maxWidth);
          final width = constraints.maxWidth / columns;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Expanded(child: _heading(title, onTap: onShowAll)),
                  if (onShowAll != null && count > columns)
                    LinkText(
                      context.l10n.downloadShowAll,
                      onTap: onShowAll,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: DesktopColors.of(context).muted,
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < count && i < columns; i++)
                    SizedBox(width: width, child: builder(context, i)),
                ],
              ),
            ],
          );
        }),
      );
}

Widget _heading(String text, {VoidCallback? onTap}) => Align(
      alignment: Alignment.centerLeft,
      child: LinkText(
        text,
        onTap: onTap,
        style: displayStyle(26),
      ),
    );

class _HomePage extends StatelessWidget {
  const _HomePage();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final library = context.watch<LibraryProvider>();
    final index = LibraryIndex.of(library);
    final navigator = context.read<DesktopNavigator>();
    if (library.trackCount == 0) {
      // Its first reading takes a few seconds.
      if (context.select<ServerLibrary, bool>((server) => server.refreshing)) {
        return _Message(l10n.serverRefreshing,
            action: const CircularProgressIndicator());
      }
      if (context.select<ServerProvider, bool>(
          (servers) => servers.profiles.isEmpty)) {
        return _Message(
          '${l10n.emptyLibraryTitle}\n${l10n.emptyDesktopBody}',
          action: FilledButton.icon(
            onPressed: () =>
                navigator.go(const DesktopPage(DesktopView.servers)),
            icon: const Icon(Icons.cloud_rounded),
            label: Text(l10n.connectServer),
          ),
        );
      }
      return _Message(
        '${l10n.emptyLibraryTitle}\n${l10n.emptyLibraryBody}',
        action: FilledButton.icon(
          onPressed:
              library.isImporting ? null : () => showMusicImportSheet(context),
          icon: const Icon(Icons.add_rounded),
          label: Text(l10n.addMyMusic),
        ),
      );
    }
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? l10n.goodMorning
        : hour < 18
            ? l10n.goodAfternoon
            : l10n.goodEvening;
    final listening =
        index.books.where((book) => book.started && !book.finished).toList();
    void open(DesktopView view) => navigator.go(DesktopPage(view));
    return CustomScrollView(
      key: const PageStorageKey('desktop-home'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(_gutter, 24, _gutter, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greeting, style: displayStyle(40)),
                const SizedBox(height: 16),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (view, label) in [
                    (DesktopView.albums, l10n.modeAlbums),
                    (DesktopView.artists, l10n.modeArtists),
                    (DesktopView.genres, l10n.modeGenres),
                    (DesktopView.playlists, l10n.modePlaylists),
                    if (index.books.isNotEmpty)
                      (DesktopView.audiobooks, l10n.modeAudiobooks),
                    (DesktopView.history, l10n.modeHistory),
                  ])
                    DesktopChip(
                      label: label,
                      selected: false,
                      onTap: () => open(view),
                    ),
                ]),
                const SizedBox(height: 20),
                _Spotlight(index: index, library: library),
                const SizedBox(height: 12),
                _QuickAccess(index: index, library: library),
              ],
            ),
          ),
        ),
        SliverList.list(children: [
          if (listening.isNotEmpty)
            _CardShelf(
              title: l10n.audiobooksInProgress,
              count: listening.length,
              onShowAll: () => open(DesktopView.audiobooks),
              builder: (context, i) => _bookCard(context, listening[i]),
            ),
          if (index.recentlyPlayedAlbums.isNotEmpty)
            _CardShelf(
              title: l10n.recentlyPlayed,
              count: index.recentlyPlayedAlbums.length,
              onShowAll: () => open(DesktopView.history),
              builder: (context, i) =>
                  _albumCard(context, index, index.recentlyPlayedAlbums[i]),
            ),
          if (index.recentlyAddedAlbums.isNotEmpty)
            _CardShelf(
              title: l10n.recentlyAdded,
              count: index.recentlyAddedAlbums.length,
              onShowAll: () => open(DesktopView.albums),
              builder: (context, i) =>
                  _albumCard(context, index, index.recentlyAddedAlbums[i]),
            ),
          if (library.playlists.isNotEmpty)
            _CardShelf(
              title: l10n.yourPlaylists,
              count: library.playlists.length,
              onShowAll: () => open(DesktopView.playlists),
              builder: (context, i) =>
                  _playlistCard(context, library.playlists[i]),
            ),
          const SizedBox(height: 32),
        ]),
      ],
    );
  }
}

/// What to go on with, larger than all the rest: the album or book that
/// plays, or else the last one heard, or else the last one added.
class _Spotlight extends StatelessWidget {
  const _Spotlight({required this.index, required this.library});
  final LibraryIndex index;
  final LibraryProvider library;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current =
        context.select<PlayerProvider, MusicTrack?>((player) => player.current);
    final added = index.recentlyAddedAlbums.firstOrNull;
    MusicTrack? track;
    DesktopPage? page;
    for (final candidate in [
      current,
      index.history.firstOrNull,
      if (added != null) index.albums[added]?.firstOrNull,
    ].nonNulls) {
      page = pageOf(library, candidate);
      if (page == null) continue;
      track = candidate;
      break;
    }
    if (track == null || page == null) return const SizedBox.shrink();
    final target = page;
    final shown = track;
    final book = target.view == DesktopView.audiobook
        ? index.books
            .where((book) => LibraryIndex.bookId(book) == target.id)
            .firstOrNull
        : null;
    final tracks = book?.chapters ?? index.albums[shown.album] ?? [shown];
    final title = book?.title ??
        (shown.album == MusicTrack.unknownAlbum ? shown.title : shown.album);
    final progress = book?.progress;
    final length = totalLength(tracks);
    final state = playbackOf(context, tracks);
    final player = context.read<PlayerProvider>();
    void open() => context.read<DesktopNavigator>().go(target);
    // Always light on dark, in both themes: the cover colors the ground.
    const text = Colors.white;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(children: [
        Positioned.fill(child: CoverLight(artworkUri: shown.artworkUri)),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xB3000000), Color(0x4D000000)],
              ),
            ),
          ),
        ),
        LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 680;
          final size = wide ? 208.0 : 136.0;
          final titleSize = title.length > 36
              ? 30.0
              : title.length > 18 || !wide
                  ? 40.0
                  : 60.0;
          Widget sleeve(double size, double radius) =>
              CollectionCover(tracks: tracks, size: size, radius: radius);
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.current
                          ? l10n.nowPlayingView
                          : index.history.isEmpty
                              ? l10n.recentlyAdded
                              : l10n.recentlyPlayed,
                      style: const TextStyle(
                        color: text,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Two lines, where a link elsewhere keeps to one.
                    Semantics(
                      link: true,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: open,
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: displayStyle(titleSize, color: text),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      [
                        l10n.metadata(book?.author ?? shown.artist),
                        if (progress != null)
                          l10n.audiobookProgress((progress * 100).floor())
                        else if (book == null)
                          l10n.trackCount(tracks.length),
                        if (length != null) length,
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: text, fontSize: 14),
                    ),
                    const SizedBox(height: 20),
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF17131F),
                          iconColor: const Color(0xFF17131F),
                          minimumSize: const Size(0, 46),
                        ),
                        onPressed: state.current
                            ? player.toggle
                            : book != null
                                ? () => resumeAudiobook(context, book)
                                : () => player.playAll(tracks),
                        icon: LoadingRing(
                          loading: state.loading,
                          size: 26,
                          color: const Color(0xFF17131F),
                          child: Icon(state.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded),
                        ),
                        label: Text(
                            state.playing ? l10n.actionPause : l10n.actionPlay),
                      ),
                      if (book == null && tracks.length > 1)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            backgroundColor: const Color(0x2EFFFFFF),
                            foregroundColor: text,
                            iconColor: text,
                            minimumSize: const Size(0, 46),
                          ),
                          onPressed: () => player.playShuffled(tracks),
                          icon: const Icon(Icons.shuffle_rounded, size: 20),
                          label: Text(l10n.shufflePlay),
                        ),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              GestureDetector(
                onTap: open,
                child: book == null
                    ? RecordSleeve(
                        size: size, playing: state.playing, cover: sleeve)
                    : sleeve(size, 10),
              ),
            ]),
          );
        }),
      ]),
    );
  }
}

/// Up to eight shortcuts: favorites, then playlists, then recent albums.
class _QuickAccess extends StatelessWidget {
  const _QuickAccess({required this.index, required this.library});
  final LibraryIndex index;
  final LibraryProvider library;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 1040
              ? 4
              : constraints.maxWidth >= 640
                  ? 3
                  : 2;
          final albums = {
            ...index.recentlyPlayedAlbums,
            ...index.recentlyAddedAlbums,
          };
          final all = <Widget>[
            _QuickTile(
              title: context.l10n.favorites,
              tracks: index.favorites,
              cover: const FavoritesCover(size: 64, radius: 0),
              page: const DesktopPage(DesktopView.favorites),
            ),
            for (final playlist in library.playlists.take(3))
              _QuickTile(
                title: playlist.name,
                tracks: library.tracksForPlaylist(playlist),
                seed: playlist.name,
                page: DesktopPage(DesktopView.playlist, playlist.id),
              ),
            for (final album in albums.take(8))
              _QuickTile(
                title: album,
                tracks: index.albums[album]!,
                page: DesktopPage(DesktopView.album, album),
              ),
          ];
          final shown = all.take(columns * 2).toList();
          const gap = 10.0;
          final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(spacing: gap, runSpacing: gap, children: [
            for (final tile in shown)
              SizedBox(width: width.floorToDouble(), child: tile),
          ]);
        },
      );
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.title,
    required this.tracks,
    required this.page,
    this.cover,
    this.seed = '',
  });
  final String title;
  final List<MusicTrack> tracks;
  final DesktopPage page;
  final Widget? cover;
  final String seed;

  @override
  Widget build(BuildContext context) {
    final state = playbackOf(context, tracks);
    final artwork =
        tracks.map((track) => track.artworkUri).nonNulls.firstOrNull;
    return Hoverable(
      builder: (context, hovered) => Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.read<DesktopNavigator>().go(page),
          child: SizedBox(
            height: 64,
            child: Stack(children: [
              Positioned.fill(
                child: CoverLight(
                  artworkUri: cover == null ? artwork : null,
                  seed: seed,
                ),
              ),
              // White text on it, whatever the cover.
              Positioned.fill(
                child: ColoredBox(
                  color: hovered
                      ? const Color(0x6E000000)
                      : const Color(0x8C000000),
                ),
              ),
              Row(children: [
                cover ??
                    CollectionCover(
                      tracks: tracks,
                      size: 64,
                      radius: 0,
                      seed: seed,
                      mosaic: page.view == DesktopView.playlist,
                    ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (tracks.isNotEmpty && (hovered || state.playing))
                  PlayCircle(
                    size: 38,
                    color: Colors.white,
                    foreground: const Color(0xFF17131F),
                    playing: state.playing,
                    loading: state.loading,
                    onPressed: () {
                      final player = context.read<PlayerProvider>();
                      state.current ? player.toggle() : player.playAll(tracks);
                    },
                  ),
                const SizedBox(width: 12),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _GridPage extends StatelessWidget {
  const _GridPage({required this.page});
  final DesktopPage page;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final library = context.watch<LibraryProvider>();
    final index = LibraryIndex.of(library);
    final String title;
    final String detail;
    final int count;
    final Widget Function(int) card;
    Widget Function(int) groups(
      DesktopView view,
      Map<String, List<MusicTrack>> groups,
    ) {
      final names = groups.keys.toList();
      return (i) => _groupCard(context, view, names[i], groups[names[i]]!);
    }

    switch (page.view) {
      case DesktopView.artists:
        title = l10n.modeArtists;
        count = index.artists.length;
        detail = l10n.artistCount(count);
        card = groups(DesktopView.artist, index.artists);
      case DesktopView.genres:
        title = l10n.modeGenres;
        count = index.genres.length;
        detail = l10n.genreCount(count);
        card = groups(DesktopView.genre, index.genres);
      case DesktopView.playlists:
        title = l10n.modePlaylists;
        count = library.playlists.length;
        detail = l10n.playlistCount(count);
        card = (i) => _playlistCard(context, library.playlists[i]);
      case DesktopView.audiobooks:
        title = l10n.modeAudiobooks;
        count = index.books.length;
        detail = l10n.audiobookBookCount(count);
        card = (i) => _bookCard(context, index.books[i]);
      default:
        final names = index.albums.keys.toList();
        title = l10n.modeAlbums;
        count = names.length;
        detail = l10n.albumCount(count);
        card = (i) => _albumCard(context, index, names[i]);
    }
    return CustomScrollView(
      key: PageStorageKey('desktop-grid-${page.view.name}'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(_gutter, 28, _gutter, 12),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: displayStyle(44),
                    ),
                    Text(
                      detail,
                      style: TextStyle(color: DesktopColors.of(context).muted),
                    ),
                  ],
                ),
              ),
              if (page.view == DesktopView.playlists)
                FilledButton.icon(
                  onPressed: () => createPlaylistDialog(context),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.newPlaylist),
                ),
            ]),
          ),
        ),
        if (count == 0)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _Message(switch (page.view) {
              DesktopView.playlists => l10n.emptyPlaylistsBody,
              DesktopView.audiobooks => l10n.audiobooksEmpty,
              _ => l10n.collectionGone,
            }),
          )
        else
          SliverPadding(
            padding:
                const EdgeInsets.fromLTRB(_gutter - 12, 0, _gutter - 12, 32),
            sliver: SliverLayoutBuilder(builder: (context, constraints) {
              final columns = _columnsFor(constraints.crossAxisExtent);
              return SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: CoverCard.heightFor(
                      context, constraints.crossAxisExtent / columns),
                ),
                itemCount: count,
                itemBuilder: (_, i) => card(i),
              );
            }),
          ),
      ],
    );
  }
}

/// An album, artist, playlist or any other list of tracks: a header washed
/// in the colors of its artwork, its actions, then the table.
class _CollectionPage extends StatelessWidget {
  const _CollectionPage({
    required this.page,
    required this.title,
    required this.tracks,
    this.kind,
    this.description = '',
    this.artist,
    this.detail,
    this.cover,
    this.circular = false,
    this.albumNumbers = false,
    this.albums = const [],
    this.playlist,
    this.book,
    this.empty,
  });

  final DesktopPage page;
  final String title;
  final List<MusicTrack> tracks;
  final String? kind;
  final String description;
  final String? artist;
  final String? detail;
  final Widget Function(double size)? cover;
  final bool circular;
  final bool albumNumbers;
  final List<String> albums;
  final MusicPlaylist? playlist;
  final Audiobook? book;
  final String? empty;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final artwork = cover != null
        ? null
        : tracks.map((track) => track.artworkUri).nonNulls.firstOrNull;
    return ArtworkScheme(
      artworkUri: artwork,
      faithful: true,
      builder: (context, scheme) {
        return CustomScrollView(
          key: PageStorageKey('desktop-${page.view.name}-${page.id}'),
          slivers: [
            SliverToBoxAdapter(
              child: _Wash(
                artworkUri: artwork,
                seed: cover == null ? title : '',
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(_gutter, 36, _gutter, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _header(context),
                      const SizedBox(height: 24),
                      _actions(context, scheme),
                    ],
                  ),
                ),
              ),
            ),
            if (albums.length > 1)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: _CardShelf(
                    title: l10n.modeAlbums,
                    count: albums.length,
                    builder: (context, i) => _albumCard(
                      context,
                      LibraryIndex.of(context.read<LibraryProvider>()),
                      albums[i],
                    ),
                  ),
                ),
              ),
            if (tracks.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _Message(
                  empty ?? l10n.collectionGone,
                  action: playlist == null
                      ? null
                      : FilledButton.icon(
                          onPressed: () =>
                              selectPlaylistTracks(context, playlist!),
                          icon: const Icon(Icons.add_rounded),
                          label: Text(l10n.addTracks),
                        ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
                sliver: DesktopTrackTable(
                  tracks: tracks,
                  playlistId: playlist?.id,
                  albumNumbers: albumNumbers,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _header(BuildContext context) {
    final l10n = context.l10n;
    final colors = DesktopColors.of(context);
    final navigator = context.read<DesktopNavigator>();
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 640;
      final size = wide ? 216.0 : 136.0;
      final record =
          page.view == DesktopView.album && constraints.maxWidth >= 720;
      // Long names step down instead of filling the page.
      final titleSize = title.length > 48
          ? 28.0
          : title.length > 24 || !wide
              ? 38.0
              : record
                  ? 60.0
                  : 72.0;
      final length = totalLength(tracks);
      final style = TextStyle(fontSize: 14, color: colors.text);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (record)
            RecordSleeve(
              size: size,
              playing: playbackOf(context, tracks).playing,
              cover: (size, radius) =>
                  CollectionCover(tracks: tracks, size: size, radius: radius),
            )
          else
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(circular ? size : 10),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x59000000),
                    blurRadius: 32,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: cover?.call(size) ??
                  CollectionCover(
                    tracks: tracks,
                    size: size,
                    radius: 10,
                    seed: title,
                    circular: circular,
                    mosaic: playlist != null || page.view == DesktopView.genre,
                  ),
            ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kind != null) Text(kind!, style: style),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: displayStyle(titleSize),
                  ),
                ),
                if (description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                Row(children: [
                  if (artist != null) ...[
                    Flexible(
                      child: LinkText(
                        l10n.metadata(artist!),
                        style: style.copyWith(fontWeight: FontWeight.w700),
                        onTap: () => navigator
                            .go(DesktopPage(DesktopView.artist, artist!)),
                      ),
                    ),
                    Text(' · ', style: style),
                  ],
                  Flexible(
                    child: Text(
                      [
                        if (detail != null) detail!,
                        if (book == null)
                          l10n.trackCount(tracks.length)
                        else if (tracks.length > 1)
                          l10n.audiobookChapters(tracks.length),
                        if (length != null) length,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ],
      );
    });
  }

  Widget _actions(BuildContext context, ColorScheme? scheme) {
    final l10n = context.l10n;
    final colors = DesktopColors.of(context);
    final player = context.read<PlayerProvider>();
    final state = playbackOf(context, tracks);
    final playlist = this.playlist;
    final book = this.book;
    return Row(children: [
      PlayCircle(
        size: 60,
        color: scheme?.primary,
        foreground: scheme?.onPrimary,
        playing: state.playing,
        loading: state.loading,
        onPressed: tracks.isEmpty
            ? null
            : state.current
                ? player.toggle
                : book != null
                    ? () => resumeAudiobook(context, book)
                    : () => player.playAll(tracks),
      ),
      const SizedBox(width: 16),
      if (book == null)
        IconButton(
          tooltip: l10n.shufflePlay,
          iconSize: 26,
          color: colors.text,
          onPressed: tracks.isEmpty ? null : () => player.playShuffled(tracks),
          icon: const Icon(Icons.shuffle_rounded),
        ),
      if (tracks.isNotEmpty)
        IconButton(
          tooltip: l10n.addToQueue,
          iconSize: 26,
          color: colors.text,
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            await player.addAllToQueue(tracks);
            messenger.showSnackBar(
                SnackBar(content: Text(l10n.addedToQueue(tracks.length))));
          },
          icon: const Icon(Icons.queue_music_rounded),
        ),
      if (tracks.any((track) => track.isStream))
        IconButton(
          tooltip: l10n.keepOnComputer,
          iconSize: 26,
          color: colors.text,
          onPressed: () => downloadTracks(context, tracks),
          icon: const Icon(Icons.download_rounded),
        ),
      if (playlist != null) ...[
        IconButton(
          tooltip: l10n.addTracks,
          iconSize: 26,
          color: colors.text,
          onPressed: () => selectPlaylistTracks(context, playlist),
          icon: const Icon(Icons.playlist_add_rounded),
        ),
        IconButton(
          tooltip: l10n.editPlaylist,
          iconSize: 22,
          color: colors.text,
          onPressed: () => editPlaylistDialog(context, playlist),
          icon: const Icon(Icons.edit_outlined),
        ),
        IconButton(
          tooltip: l10n.delete,
          iconSize: 22,
          color: colors.text,
          onPressed: () async {
            final library = context.read<LibraryProvider>();
            final navigator = context.read<DesktopNavigator>();
            if (!await confirmDeletePlaylist(context, playlist.name)) return;
            await library.deletePlaylist(playlist.id);
            navigator.forget(page);
          },
          icon: const Icon(Icons.delete_outline_rounded),
        ),
      ] else if (tracks.isNotEmpty && book == null)
        IconButton(
          tooltip: l10n.addToPlaylist,
          iconSize: 26,
          color: colors.text,
          onPressed: () => showAddToPlaylistSheet(context, tracks),
          icon: const Icon(Icons.playlist_add_rounded),
        ),
    ]);
  }
}

class _SearchPage extends StatefulWidget {
  const _SearchPage();

  @override
  State<_SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<_SearchPage> {
  LibraryIndex? _index;
  String? _query;
  List<MusicTrack> _tracks = const [];
  List<String> _artists = const [];
  List<String> _albums = const [];
  List<Audiobook> _books = const [];

  /// Only searches again when the text or the library changed: the page also
  /// rebuilds for playback.
  void _search(LibraryIndex index, String query) {
    if (identical(index, _index) && query == _query) return;
    _index = index;
    _query = query;
    bool matches(String value) => LibraryProvider.matchesQuery(value, query);
    final titles = <MusicTrack>[];
    final others = <MusicTrack>[];
    for (final track in index.tracks) {
      if (matches(track.title)) {
        titles.add(track);
      } else if (matches(track.artist) || matches(track.album)) {
        others.add(track);
      }
    }
    _tracks = [...titles, ...others];
    _artists = index.artists.keys
        .where((name) => name != MusicTrack.unknownArtist && matches(name))
        .toList();
    _albums = index.albums.keys
        .where((name) => name != MusicTrack.unknownAlbum && matches(name))
        .toList();
    _books = index.books
        .where((book) => matches(book.title) || matches(book.author))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final library = context.watch<LibraryProvider>();
    final navigator = context.watch<DesktopNavigator>();
    final query = navigator.query.trim();
    if (query.isEmpty) return _recent(context, library, navigator);
    final index = LibraryIndex.of(library);
    _search(index, query);
    final playlists = library.playlists
        .where((playlist) =>
            LibraryProvider.matchesQuery(playlist.name, query) ||
            LibraryProvider.matchesQuery(playlist.description, query))
        .toList();
    if (_tracks.isEmpty &&
        _artists.isEmpty &&
        _albums.isEmpty &&
        _books.isEmpty &&
        playlists.isEmpty) {
      return _Message('${l10n.noResultsFor(query)}\n${l10n.noResultsHint}');
    }
    return CustomScrollView(
      // A new search starts from the top.
      key: PageStorageKey('desktop-search-$query'),
      slivers: [
        SliverList.list(children: [
          if (_artists.isNotEmpty)
            _CardShelf(
              title: l10n.modeArtists,
              count: _artists.length,
              builder: (context, i) => _groupCard(context, DesktopView.artist,
                  _artists[i], index.artists[_artists[i]]!),
            ),
          if (_albums.isNotEmpty)
            _CardShelf(
              title: l10n.modeAlbums,
              count: _albums.length,
              builder: (context, i) => _albumCard(context, index, _albums[i]),
            ),
          if (playlists.isNotEmpty)
            _CardShelf(
              title: l10n.modePlaylists,
              count: playlists.length,
              builder: (context, i) => _playlistCard(context, playlists[i]),
            ),
          if (_books.isNotEmpty)
            _CardShelf(
              title: l10n.modeAudiobooks,
              count: _books.length,
              builder: (context, i) => _bookCard(context, _books[i]),
            ),
          if (_tracks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(_gutter, 24, _gutter, 4),
              child: _heading(l10n.modeTracks),
            ),
        ]),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
          sliver: DesktopTrackTable(
            tracks: _tracks,
            showHeader: _tracks.isNotEmpty,
            // A search that led to playback is worth suggesting again.
            onPlayed: () => library.rememberSearch(query),
          ),
        ),
      ],
    );
  }

  Widget _recent(
    BuildContext context,
    LibraryProvider library,
    DesktopNavigator navigator,
  ) {
    final l10n = context.l10n;
    final searches = library.recentSearches;
    if (searches.isEmpty) return _Message(l10n.searchPrompt);
    return ListView(
      padding: const EdgeInsets.all(_gutter),
      children: [
        Row(children: [
          Expanded(child: _heading(l10n.recentSearches)),
          TextButton(
            onPressed: library.clearRecentSearches,
            child: Text(l10n.clearRecentSearches),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final search in searches)
            DesktopChip(
              label: search,
              selected: false,
              onTap: () => navigator.search(search),
            ),
        ]),
      ],
    );
  }
}
