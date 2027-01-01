import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/library_index.dart';
import '../../models/music_track.dart';
import '../../providers/book_guide_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../widgets/book_bookmarks.dart';
import '../../widgets/book_slideshow.dart';
import '../../widgets/track_artwork.dart';
import '../now_playing_screen.dart';
import 'desktop_navigation.dart';
import 'desktop_theme.dart';
import 'desktop_widgets.dart';

/// The page of the album or book [track] belongs to, if it has one here.
DesktopPage? pageOf(LibraryProvider library, MusicTrack track) {
  if (library.trackById(track.id) == null) return null;
  if (!track.isAudiobook) return DesktopPage(DesktopView.album, track.album);
  for (final book in LibraryIndex.of(library).books) {
    if (book.chapters.any((chapter) => chapter.id == track.id)) {
      return DesktopPage(DesktopView.audiobook, LibraryIndex.bookId(book));
    }
  }
  return null;
}

/// What plays on the left, transport in the centre, volume and panels on the
/// right, along the whole foot of the window.
class DesktopPlayerBar extends StatelessWidget {
  const DesktopPlayerBar({super.key, required this.panel});

  final DesktopPanel? panel;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final track = player.current;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: DesktopColors.of(context).glass,
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 88,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 1000;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Expanded(
                    flex: 3,
                    child: track == null
                        ? const SizedBox.shrink()
                        : _CurrentTrack(track: track),
                  ),
                  Expanded(flex: 4, child: _Transport(player: player)),
                  Expanded(
                    flex: 3,
                    child:
                        _Tools(player: player, panel: panel, compact: compact),
                  ),
                ]),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CurrentTrack extends StatelessWidget {
  const _CurrentTrack({required this.track});
  final MusicTrack track;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final l10n = context.l10n;
    final library = context.watch<LibraryProvider>();
    final navigator = context.read<DesktopNavigator>();
    final page = pageOf(library, track);
    // The queue holds snapshots; the library owns the live favorite state,
    // and a stream from a server has none.
    final favorite = library.isFavorite(track.id);
    return Row(children: [
      TrackArtwork(
        track: track,
        size: 64,
        borderRadius: BorderRadius.circular(10),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinkText(
              track.title,
              onTap: page == null ? null : () => navigator.go(page),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            LinkText(
              l10n.metadata(track.artist),
              onTap: page == null || track.isAudiobook
                  ? null
                  : () => navigator
                      .go(DesktopPage(DesktopView.artist, track.artist)),
              style: TextStyle(fontSize: 12, color: colors.muted),
            ),
          ],
        ),
      ),
      if (favorite != null)
        IconButton(
          tooltip: favorite ? l10n.removeFavorite : l10n.addFavorite,
          iconSize: 18,
          color: favorite ? colors.accent : colors.muted,
          onPressed: () => library.toggleFavorite(track.id),
          icon: Icon(favorite
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded),
        ),
    ]);
  }
}

class _Transport extends StatelessWidget {
  const _Transport({required this.player});
  final PlayerProvider player;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final l10n = context.l10n;
    final track = player.current;
    final enabled = track != null;
    // A book is moved through by chapters and half minutes; shuffling or
    // repeating it makes no sense.
    final book = track?.isAudiobook ?? false;
    final chapters = track?.chapters.isNotEmpty ?? false;
    Widget button(
      IconData icon,
      String tooltip,
      VoidCallback? onPressed, {
      bool active = false,
      double size = 20,
    }) =>
        IconButton(
          tooltip: tooltip,
          isSelected: active,
          onPressed: onPressed,
          iconSize: size,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          padding: EdgeInsets.zero,
          color: active ? colors.accent : colors.muted,
          icon: Icon(icon),
        );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (book)
              button(Icons.replay_30_rounded, l10n.rewind30,
                  () => player.skipBy(const Duration(seconds: -30)))
            else
              button(
                Icons.shuffle_rounded,
                player.shuffleEnabled
                    ? l10n.shuffleDisable
                    : l10n.shuffleEnable,
                enabled ? player.toggleShuffle : null,
                active: player.shuffleEnabled,
              ),
            const SizedBox(width: 8),
            button(
              Icons.skip_previous_rounded,
              chapters ? l10n.previousChapter : l10n.actionPrevious,
              chapters
                  ? player.previousChapter
                  : player.hasPrevious
                      ? player.previous
                      : null,
              size: 28,
            ),
            const SizedBox(width: 10),
            PlayCircle(
              playing: player.playing,
              loading: player.loading,
              size: 42,
              onPressed: enabled ? player.toggle : null,
            ),
            const SizedBox(width: 10),
            button(
              Icons.skip_next_rounded,
              chapters ? l10n.nextChapter : l10n.actionNext,
              chapters
                  ? player.nextChapter
                  : player.hasNext
                      ? player.next
                      : null,
              size: 28,
            ),
            const SizedBox(width: 8),
            if (book)
              button(Icons.forward_30_rounded, l10n.forward30,
                  () => player.skipBy(const Duration(seconds: 30)))
            else
              button(
                player.loopMode == LoopMode.one
                    ? Icons.repeat_one_rounded
                    : Icons.repeat_rounded,
                switch (player.loopMode) {
                  LoopMode.off => l10n.repeatQueue,
                  LoopMode.all => l10n.repeatTrack,
                  LoopMode.one => l10n.repeatOff,
                },
                enabled ? player.cycleLoopMode : null,
                active: player.loopMode != LoopMode.off,
              ),
          ]),
        ),
        const SizedBox(height: 2),
        _Progress(player: player),
      ],
    );
  }
}

/// Spans the current chapter of an audiobook: eighteen hours on one slider
/// cannot be aimed at. The times then give the whole book on hover.
class _Progress extends StatelessWidget {
  const _Progress({required this.player});
  final PlayerProvider player;

  @override
  Widget build(BuildContext context) {
    final track = player.current;
    // A restored queue has no player duration until the track loads.
    final duration = player.duration > Duration.zero
        ? player.duration
        : Duration(milliseconds: track?.durationMs ?? 0);
    final total = duration.inMilliseconds;
    Widget time(String text, Alignment alignment) => SizedBox(
          width: 52,
          child: Align(
            alignment: alignment,
            child: Text(
              text,
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                color: DesktopColors.of(context).muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: ValueListenableBuilder<Duration>(
        valueListenable: player.positionListenable,
        builder: (context, position, _) {
          final l10n = context.l10n;
          final at = position.inMilliseconds;
          final chapter = track != null && track.isAudiobook
              ? track.chapterIndexAt(at)
              : -1;
          final bounds = chapter >= 0
              ? track!.chapterBoundsAt(at, total)
              : (start: 0, end: total);
          final start = Duration(milliseconds: bounds.start);
          final span = Duration(milliseconds: bounds.end) - start;
          final known = track != null && span > Duration.zero;
          Widget hint(Widget child) => chapter < 0
              ? child
              : Tooltip(
                  message:
                      '${l10n.chapterPosition(chapter + 1, track!.chapters.length)}\n'
                      '${formatTime(position)} / ${formatTime(duration)}',
                  child: child,
                );
          return Row(children: [
            hint(time(track == null ? '' : formatTime(position - start),
                Alignment.centerRight)),
            Expanded(
              child: SlimSlider(
                // A drag must not carry over to the next chapter.
                key: ValueKey('${track?.id}#$chapter'),
                value: known
                    ? (position - start).inMilliseconds / span.inMilliseconds
                    : 0,
                label: (value) => formatTime(span * value),
                onChangeEnd:
                    known ? (value) => player.seek(start + span * value) : null,
              ),
            ),
            hint(time(known ? formatTime(span) : '', Alignment.centerLeft)),
          ]);
        },
      ),
    );
  }
}

class _Tools extends StatelessWidget {
  const _Tools({
    required this.player,
    required this.panel,
    required this.compact,
  });
  final PlayerProvider player;
  final DesktopPanel? panel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final l10n = context.l10n;
    final track = player.current;
    final navigator = context.read<DesktopNavigator>();
    Widget toggle(DesktopPanel value, IconData icon, String tooltip) =>
        IconButton(
          tooltip: tooltip,
          isSelected: panel == value,
          iconSize: 19,
          constraints: const BoxConstraints.tightFor(width: 34, height: 36),
          padding: EdgeInsets.zero,
          color: panel == value ? colors.accent : colors.muted,
          onPressed: track == null
              ? null
              : () => navigator.showPanel(panel == value ? null : value),
          icon: Icon(icon),
        );
    return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
      if (!compact) ...[
        if (track != null && track.isAudiobook) ...[
          _SpeedMenu(player: player),
          IconButton(
            tooltip: l10n.bookmarks,
            iconSize: 19,
            constraints: const BoxConstraints.tightFor(width: 34, height: 36),
            padding: EdgeInsets.zero,
            color: colors.muted,
            onPressed: () => showBookBookmarksSheet(context, track),
            icon: const Icon(Icons.bookmarks_outlined),
          ),
        ],
        IconButton(
          tooltip: l10n.sleepTimer,
          iconSize: 19,
          constraints: const BoxConstraints.tightFor(width: 34, height: 36),
          padding: EdgeInsets.zero,
          color: player.sleepTimerActive ? colors.accent : colors.muted,
          onPressed: track == null ? null : () => showSleepTimerSheet(context),
          icon: Icon(player.sleepTimerActive
              ? Icons.bedtime_rounded
              : Icons.bedtime_outlined),
        ),
      ],
      toggle(DesktopPanel.nowPlaying, Icons.art_track_rounded,
          l10n.nowPlayingView),
      if (track == null || !track.isAudiobook)
        toggle(DesktopPanel.lyrics, Icons.lyrics_outlined, l10n.lyrics)
      else if (context.watch<BookGuideProvider>().guideOf(track) != null) ...[
        toggle(DesktopPanel.guide, Icons.auto_stories_outlined, l10n.guideOpen),
        IconButton(
          tooltip: l10n.slideshow,
          iconSize: 19,
          constraints: const BoxConstraints.tightFor(width: 34, height: 36),
          padding: EdgeInsets.zero,
          color: colors.muted,
          onPressed: () => showBookSlideshow(context),
          icon: const Icon(Icons.slideshow_rounded),
        ),
      ],
      toggle(DesktopPanel.queue, Icons.queue_music_rounded, l10n.queue),
      const SizedBox(width: 4),
      Flexible(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: _Volume(player: player),
        ),
      ),
    ]);
  }
}

class _SpeedMenu extends StatelessWidget {
  const _SpeedMenu({required this.player});
  final PlayerProvider player;

  @override
  Widget build(BuildContext context) => PopupMenuButton<double>(
        tooltip: context.l10n.playbackSpeed,
        initialValue: player.speed,
        onSelected: player.setSpeed,
        itemBuilder: (_) => [
          for (final value in SpeedButton.speeds)
            CheckedPopupMenuItem(
              value: value,
              checked: value == player.speed,
              child: Text('${value}x'),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Text(
            '${player.speed}x',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: player.speed == 1
                  ? DesktopColors.of(context).muted
                  : DesktopColors.of(context).accent,
            ),
          ),
        ),
      );
}

/// Volume with a mute button; the wheel changes it too.
class _Volume extends StatefulWidget {
  const _Volume({required this.player});
  final PlayerProvider player;

  @override
  State<_Volume> createState() => _VolumeState();
}

class _VolumeState extends State<_Volume> {
  double _beforeMute = 1;

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final l10n = context.l10n;
    final volume = player.volume;
    return Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {
          final step = event.scrollDelta.dy < 0 ? .05 : -.05;
          player.setVolume((player.volume + step).clamp(0.0, 1.0));
        });
      },
      child: Row(children: [
        IconButton(
          tooltip: volume == 0 ? l10n.unmute : l10n.mute,
          iconSize: 19,
          constraints: const BoxConstraints.tightFor(width: 34, height: 36),
          padding: EdgeInsets.zero,
          color: DesktopColors.of(context).muted,
          onPressed: () {
            if (volume == 0) {
              player.setVolume(_beforeMute);
            } else {
              _beforeMute = volume;
              player.setVolume(0);
            }
          },
          icon: Icon(switch (volume) {
            0 => Icons.volume_off_rounded,
            < .5 => Icons.volume_down_rounded,
            _ => Icons.volume_up_rounded,
          }),
        ),
        Expanded(
          child: SlimSlider(
            value: volume,
            label: (value) => l10n.volumePercent((value * 100).round()),
            onChanged: player.setVolume,
          ),
        ),
      ]),
    );
  }
}
