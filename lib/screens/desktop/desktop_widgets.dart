import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/music_track.dart';
import '../../providers/player_provider.dart';
import '../../widgets/loading_ring.dart';
import '../../widgets/track_artwork.dart';
import 'desktop_ambience.dart';
import 'desktop_theme.dart';

/// `m:ss`, or `h:mm:ss` from an hour.
String formatTime(Duration value) {
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (value.inHours == 0) return '${value.inMinutes}:$seconds';
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  return '${value.inHours}:$minutes:$seconds';
}

/// Total length of [tracks], such as `1 h 12 min`; null when none is known.
String? totalLength(Iterable<MusicTrack> tracks) {
  final total = Duration(
    milliseconds: tracks.fold(0, (sum, track) => sum + (track.durationMs ?? 0)),
  );
  if (total == Duration.zero) return null;
  final minutes = total.inMinutes;
  return minutes < 60
      ? '${minutes < 1 ? 1 : minutes} min'
      : '${minutes ~/ 60} h ${minutes % 60} min';
}

/// Cover of an album, artist or playlist. A mix of four albums or more shows
/// four of them, so playlists are told apart at a glance.
class CollectionCover extends StatelessWidget {
  const CollectionCover({
    super.key,
    required this.tracks,
    required this.size,
    this.radius = 8,
    this.circular = false,
    this.icon = Icons.queue_music_rounded,
    this.mosaic = false,
    this.seed = '',
  });

  final List<MusicTrack> tracks;
  final double size;
  final double radius;
  final bool circular;
  final bool mosaic;

  /// Picks the colors when there is no track to take an artwork from.
  final String seed;

  /// Shown when there is no track to take an artwork from.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(circular ? size : radius);
    if (tracks.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: seedGradient(seed),
          ),
          borderRadius: borderRadius,
        ),
        child: Icon(icon, size: size * .42, color: Colors.white),
      );
    }
    if (mosaic) {
      final seen = <String>{};
      final covers = <MusicTrack>[];
      for (final track in tracks) {
        if (track.artworkUri != null && seen.add(track.album)) {
          covers.add(track);
          if (covers.length == 4) break;
        }
      }
      if (covers.length == 4) {
        return ClipRRect(
          borderRadius: borderRadius,
          child: SizedBox.square(
            dimension: size,
            child: Wrap(children: [
              for (final track in covers)
                TrackArtwork(
                  track: track,
                  size: size / 2,
                  borderRadius: BorderRadius.zero,
                ),
            ]),
          ),
        );
      }
    }
    // The first track may be the only one without its artwork embedded.
    final track = tracks.firstWhere(
      (track) => track.artworkUri != null,
      orElse: () => tracks.first,
    );
    return TrackArtwork(track: track, size: size, borderRadius: borderRadius);
  }
}

/// The favorites' own cover.
class FavoritesCover extends StatelessWidget {
  const FavoritesCover({super.key, required this.size, this.radius = 6});
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF7C4DFF), Color(0xFFE53E7F)],
          ),
          borderRadius: BorderRadius.circular(radius),
        ),
        child:
            Icon(Icons.favorite_rounded, size: size * .44, color: Colors.white),
      );
}

/// Whether the queue was started from [tracks], and whether it is running.
({bool current, bool playing, bool loading}) playbackOf(
  BuildContext context,
  List<MusicTrack> tracks,
) {
  final ids = {for (final track in tracks) track.id};
  return _playback(context, (player) => player.isPlayingFrom(ids));
}

/// Whether [track] is the current one, and whether it is running.
({bool current, bool playing, bool loading}) trackPlayback(
  BuildContext context,
  MusicTrack track,
) =>
    _playback(context, (player) => player.current?.id == track.id);

({bool current, bool playing, bool loading}) _playback(
  BuildContext context,
  bool Function(PlayerProvider) test,
) =>
    context
        .select<PlayerProvider, ({bool current, bool playing, bool loading})>(
            (player) {
      final current = test(player);
      return (
        current: current,
        playing: current && player.playing,
        loading: current && player.loading,
      );
    });

/// The round play button, the one filled accent of a page.
class PlayCircle extends StatelessWidget {
  const PlayCircle({
    super.key,
    required this.onPressed,
    this.playing = false,
    this.loading = false,
    this.size = 48,
    this.color,
    this.foreground,
  });

  final VoidCallback? onPressed;
  final bool playing;

  /// Rings the button while the server has yet to answer.
  final bool loading;
  final double size;
  final Color? color;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final button = IconButton(
      tooltip: playing ? context.l10n.actionPause : context.l10n.actionPlay,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: color ?? colors.accent,
        foregroundColor: foreground ?? colors.onAccent,
        disabledBackgroundColor: colors.raised,
        disabledForegroundColor: colors.muted,
      ),
      iconSize: size * .58,
      icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
    );
    return LoadingRing(
      loading: loading,
      size: size - 4,
      color: foreground ?? colors.onAccent,
      child: button,
    );
  }
}

/// Tells its builder whether the pointer is over it.
class Hoverable extends StatefulWidget {
  const Hoverable({super.key, required this.builder, this.onLinger});
  final Widget Function(BuildContext context, bool hovered) builder;

  /// Called once the pointer rests on it rather than passing over.
  final VoidCallback? onLinger;

  @override
  State<Hoverable> createState() => _HoverableState();
}

class _HoverableState extends State<Hoverable> {
  bool _hovered = false;
  Timer? _linger;

  @override
  void dispose() {
    _linger?.cancel();
    super.dispose();
  }

  void _hover(bool hovered) {
    _linger?.cancel();
    if (hovered && widget.onLinger != null) {
      _linger = Timer(
          const Duration(milliseconds: 150), () => widget.onLinger?.call());
    }
    setState(() => _hovered = hovered);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => _hover(true),
        onExit: (_) => _hover(false),
        child: widget.builder(context, _hovered),
      );
}

/// A cover with its name; hovering reveals its play button.
class CoverCard extends StatelessWidget {
  const CoverCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.cover,
    required this.onOpen,
    required this.onPlay,
  });

  static const _padding = 12.0;

  /// Height of a card [width] wide, for grids that need it up front.
  static double heightFor(BuildContext context, double width) =>
      width + 14 + MediaQuery.textScalerOf(context).scale(42);

  final String title;
  final String subtitle;
  final List<MusicTrack> tracks;
  final Widget Function(double size) cover;
  final VoidCallback onOpen;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final state = playbackOf(context, tracks);
    return Hoverable(
      builder: (context, hovered) => Material(
        color: hovered ? colors.hover : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(_padding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) => Stack(
                    children: [
                      AnimatedScale(
                        scale: hovered ? 1.03 : 1,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        child: cover(constraints.maxWidth),
                      ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: _Reveal(
                          visible: hovered || state.playing,
                          child: PlayCircle(
                            playing: state.playing,
                            loading: state.loading,
                            size: 44,
                            onPressed: state.current
                                ? context.read<PlayerProvider>().toggle
                                : onPlay,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: state.current ? colors.accent : colors.text,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 13, height: 1.4, color: colors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades a control in on hover. Hidden, it stays reachable by keyboard and
/// screen readers but lets clicks through to what it covers.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.visible, required this.child});
  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          alwaysIncludeSemantics: true,
          duration: const Duration(milliseconds: 140),
          child: child,
        ),
      );
}

/// Text that opens a page: underlined under the pointer.
class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, required this.onTap, this.style});
  final String text;
  final VoidCallback? onTap;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) {
      return Text(text,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    }
    return Hoverable(
      builder: (context, hovered) => Semantics(
        link: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (style ?? const TextStyle()).copyWith(
                decoration: hovered ? TextDecoration.underline : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A slim slider whose thumb only shows under the pointer. While dragging it
/// follows the hand and reports the value through [onChangeEnd].
class SlimSlider extends StatefulWidget {
  const SlimSlider({
    super.key,
    required this.value,
    required this.label,
    this.onChanged,
    this.onChangeEnd,
  });

  /// From 0 to 1.
  final double value;
  final String Function(double value) label;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  State<SlimSlider> createState() => _SlimSliderState();
}

class _SlimSliderState extends State<SlimSlider> {
  double? _dragged;

  bool get _enabled => widget.onChanged != null || widget.onChangeEnd != null;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    return Hoverable(builder: (context, hovered) {
      final active = _enabled && (hovered || _dragged != null);
      return SliderTheme(
        data: SliderThemeData(
          trackHeight: 4,
          activeTrackColor: active ? colors.accent : colors.text,
          inactiveTrackColor: colors.selected,
          disabledActiveTrackColor: colors.muted,
          disabledInactiveTrackColor: colors.selected,
          thumbColor: colors.text,
          thumbShape: RoundSliderThumbShape(
            enabledThumbRadius: active ? 6 : 0,
            disabledThumbRadius: 0,
            elevation: 0,
            pressedElevation: 0,
          ),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
          overlayColor: Colors.transparent,
          trackShape: const RoundedRectSliderTrackShape(),
        ),
        child: SizedBox(
          height: 20,
          child: Slider(
            value: (_dragged ?? widget.value).clamp(0.0, 1.0),
            semanticFormatterCallback: widget.label,
            onChanged: !_enabled
                ? null
                : (value) {
                    setState(() => _dragged = value);
                    widget.onChanged?.call(value);
                  },
            onChangeEnd: (value) {
              setState(() => _dragged = null);
              widget.onChangeEnd?.call(value);
            },
          ),
        ),
      );
    });
  }
}
