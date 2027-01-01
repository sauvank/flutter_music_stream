import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/music_track.dart';
import '../../providers/book_guide_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../widgets/book_characters.dart';
import '../../widgets/book_guide_panel.dart';
import '../../widgets/book_resume.dart';
import '../../widgets/book_scene.dart';
import '../../widgets/track_artwork.dart';
import '../lyrics_sheet.dart';
import '../now_playing_screen.dart';
import 'desktop_navigation.dart';
import 'desktop_player_bar.dart';
import 'desktop_theme.dart';
import 'desktop_widgets.dart';

/// Right of the page: the current track, the queue or the lyrics.
class DesktopSidePanel extends StatelessWidget {
  const DesktopSidePanel({super.key, required this.panel});
  final DesktopPanel panel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final track =
        context.select<PlayerProvider, MusicTrack?>((player) => player.current);
    if (track == null) return const SizedBox.shrink();
    // Books have no lyrics to look up, and only some have a guide.
    final missing = switch (panel) {
      DesktopPanel.lyrics => track.isAudiobook,
      DesktopPanel.guide =>
        context.watch<BookGuideProvider>().guideOf(track) == null,
      _ => false,
    };
    final shown = missing ? DesktopPanel.nowPlaying : panel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
          child: Row(children: [
            Expanded(
              child: Text(
                switch (shown) {
                  DesktopPanel.nowPlaying => l10n.nowPlayingView,
                  DesktopPanel.queue => l10n.queue,
                  DesktopPanel.lyrics => l10n.lyrics,
                  DesktopPanel.guide => l10n.guideOpen,
                },
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: displayStyle(18),
              ),
            ),
            IconButton(
              tooltip: l10n.closePanel,
              iconSize: 20,
              color: DesktopColors.of(context).muted,
              onPressed: () => context.read<DesktopNavigator>().showPanel(null),
              icon: const Icon(Icons.close_rounded),
            ),
          ]),
        ),
        Expanded(
          child: switch (shown) {
            DesktopPanel.nowPlaying => _NowPlaying(track: track),
            DesktopPanel.queue => const _Queue(),
            DesktopPanel.lyrics =>
              LyricsSheet(key: ValueKey(track.id), track: track),
            DesktopPanel.guide => BookGuidePanel(key: ValueKey(track.id)),
          },
        ),
      ],
    );
  }
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying({required this.track});
  final MusicTrack track;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = DesktopColors.of(context);
    final player = context.watch<PlayerProvider>();
    final navigator = context.read<DesktopNavigator>();
    final page = pageOf(context.watch<LibraryProvider>(), track);
    final queue = player.queue;
    final next = (player.currentIndex ?? -1) + 1;
    // Shuffled, the player picks the order: the list would announce the
    // wrong tracks.
    final upcoming = player.shuffleEnabled || next == 0
        ? const <MusicTrack>[]
        : queue.skip(next).take(4).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      children: [
        LayoutBuilder(
          builder: (context, constraints) => ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox.square(
              dimension: constraints.maxWidth,
              child: BookSceneCover(
                track: track,
                child: TrackArtwork(
                  track: track,
                  size: constraints.maxWidth,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          track.title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: displayStyle(26),
        ),
        const SizedBox(height: 4),
        LinkText(
          l10n.metadata(track.artist),
          style: TextStyle(fontSize: 15, color: colors.muted),
          onTap: page == null || track.isAudiobook
              ? null
              : () =>
                  navigator.go(DesktopPage(DesktopView.artist, track.artist)),
        ),
        if (track.album != MusicTrack.unknownAlbum) ...[
          const SizedBox(height: 2),
          LinkText(
            track.album,
            style: TextStyle(fontSize: 13, color: colors.muted),
            onTap: page == null ? null : () => navigator.go(page),
          ),
        ],
        if (track.isAudiobook) ...[
          BookResumeCards(track: track),
          BookSceneFaces(track: track),
        ],
        if (track.chapters.isNotEmpty) ...[
          const SizedBox(height: 24),
          _title(l10n.chapters),
          const SizedBox(height: 4),
          _Chapters(track: track, player: player),
        ] else if (upcoming.isNotEmpty) ...[
          const SizedBox(height: 24),
          Row(children: [
            _title(l10n.upNext),
            const Spacer(),
            const SizedBox(width: 12),
            Flexible(
              child: LinkText(
                l10n.queue,
                onTap: () => navigator.showPanel(DesktopPanel.queue),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.muted,
                ),
              ),
            ),
          ]),
          for (final (i, item) in upcoming.indexed)
            _QueueTile(
              track: item,
              onTap: () => player.playAt(next + i),
            ),
        ],
      ],
    );
  }

  static Widget _title(String text) => Text(
        text,
        style: displayStyle(17),
      );
}

class _Chapters extends StatelessWidget {
  const _Chapters({required this.track, required this.player});
  final MusicTrack track;
  final PlayerProvider player;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    // A book not opened yet stands at 0:00: its bookmark tells better.
    final bookmark = context.select<LibraryProvider, int>(
        (library) => (library.trackById(track.id) ?? track).lastPositionMs);
    return ValueListenableBuilder<Duration>(
      valueListenable: player.positionListenable,
      builder: (context, position, _) {
        final active = track.chapterIndexAt(
            position > Duration.zero ? position.inMilliseconds : bookmark);
        return Column(children: [
          for (final (i, chapter) in track.chapters.indexed)
            InkWell(
              onTap: () => player.seekToChapter(i),
              borderRadius: BorderRadius.circular(8),
              child: Ink(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  color:
                      i == active ? colors.accent.withValues(alpha: .16) : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  if (i == active) ...[
                    Icon(Icons.graphic_eq_rounded,
                        size: 18, color: colors.accent),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      chapterTitle(chapter) ??
                          context.l10n.chapterDefault(i + 1),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: i == active ? FontWeight.w800 : null,
                        color: i == active ? colors.accent : colors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    formatTime(Duration(milliseconds: chapter.startMs)),
                    style: TextStyle(fontSize: 13, color: colors.muted),
                  ),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}

class _Queue extends StatelessWidget {
  const _Queue();

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final l10n = context.l10n;
    final player = context.watch<PlayerProvider>();
    final queue = player.queue;
    final current = player.currentIndex;
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      buildDefaultDragHandles: false,
      itemCount: queue.length,
      onReorder: (from, to) {
        if (to > from) to--;
        player.moveQueueItem(from, to);
      },
      itemBuilder: (context, index) => _QueueTile(
        key: ValueKey('${queue[index].id}-$index'),
        track: queue[index],
        current: index == current,
        onTap: () => player.playAt(index),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: l10n.removeFromQueue,
            iconSize: 16,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
            color: colors.muted,
            onPressed: () => player.removeFromQueue(index),
            icon: const Icon(Icons.close_rounded),
          ),
          ReorderableDragStartListener(
            index: index,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: SizedBox(
                width: 28,
                height: 40,
                child: Icon(Icons.drag_handle_rounded,
                    size: 18, color: colors.muted),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({
    super.key,
    required this.track,
    required this.onTap,
    this.current = false,
    this.trailing,
  });
  final MusicTrack track;
  final VoidCallback onTap;
  final bool current;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        hoverColor: colors.hover,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            TrackArtwork(
              track: track,
              size: 44,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: current ? colors.accent : colors.text,
                    ),
                  ),
                  Text(
                    context.l10n.metadata(track.artist),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: colors.muted),
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ]),
        ),
      ),
    );
  }
}
