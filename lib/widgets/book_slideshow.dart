import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../models/book_guide.dart';
import '../models/music_track.dart';
import '../providers/book_guide_provider.dart';
import '../providers/player_provider.dart';
import '../screens/desktop/desktop_shell.dart';
import '../screens/desktop/desktop_widgets.dart';
import '../screens/now_playing_screen.dart';
import '../services/display_service.dart';
import 'book_characters.dart';
import 'book_scene.dart';
import 'book_text_view.dart';
import 'heard_so_far.dart';
import 'loading_ring.dart';

/// What the slideshow shows, each one on or off.
enum SlideshowPart { picture, characters, text }

/// The book told over the whole screen: its pictures, who is there and the
/// words being read, over the controls.
Future<void> showBookSlideshow(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const BookSlideshow(),
      ),
    );

class BookSlideshow extends StatefulWidget {
  const BookSlideshow({super.key});

  @override
  State<BookSlideshow> createState() => _BookSlideshowState();
}

class _BookSlideshowState extends State<BookSlideshow> {
  static const _key = 'slideshow_parts_v1';

  late final _player = context.read<PlayerProvider>();
  var _parts = SlideshowPart.values.toSet();
  bool? _awake;

  @override
  void initState() {
    super.initState();
    _player.addListener(_keepAwake);
    _keepAwake();
    unawaited(_load());
  }

  @override
  void dispose() {
    _player.removeListener(_keepAwake);
    unawaited(DisplayService.set(fullScreen: false, awake: false));
    super.dispose();
  }

  /// Paused, the screen may turn off as usual.
  void _keepAwake() {
    final playing = _player.playing;
    if (playing == _awake) return;
    _awake = playing;
    unawaited(DisplayService.set(fullScreen: true, awake: playing));
  }

  Future<void> _load() async {
    final names = (await SharedPreferences.getInstance()).getStringList(_key);
    final parts = SlideshowPart.values
        .where((part) => names?.contains(part.name) ?? true);
    if (mounted && parts.isNotEmpty) setState(() => _parts = parts.toSet());
  }

  Future<void> _toggle(SlideshowPart part) async {
    final parts = {..._parts};
    if (!parts.remove(part)) parts.add(part);
    setState(() => _parts = parts);
    await (await SharedPreferences.getInstance())
        .setStringList(_key, [for (final part in parts) part.name]);
  }

  @override
  Widget build(BuildContext context) {
    final track = context.watch<PlayerProvider>().current;
    final guide = context.watch<BookGuideProvider>().guideOf(track);
    final base = Theme.of(context);
    final theme = ThemeData(
      fontFamily: base.textTheme.bodyMedium?.fontFamily,
      platform: base.platform,
      colorScheme: ColorScheme.fromSeed(
        seedColor: base.colorScheme.primary,
        brightness: Brightness.dark,
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: DesktopShortcuts(
        child: Theme(
          data: theme,
          child: Scaffold(
            backgroundColor: Colors.black,
            body: track == null || guide == null
                ? const SafeArea(
                    child: Align(
                      alignment: Alignment.topRight,
                      child: CloseButton(),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, box) =>
                        _slide(track, guide, box.biggest),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _slide(MusicTrack track, BookGuide guide, Size size) {
    final wide = size.width > size.height;
    final picture =
        _parts.contains(SlideshowPart.picture) && guide.scenes.isNotEmpty;
    final file = _parts.contains(SlideshowPart.text) ? guide.text : null;
    final faces = _parts.contains(SlideshowPart.characters)
        ? BookSceneFaces(track: track)
        : null;
    final caption = picture && file != null
        ? BookTextCaption(
            track: track,
            guide: guide,
            file: file,
            fontSize: size.shortestSide < 500 ? 17 : 22,
          )
        : null;
    final Widget middle;
    if (!picture) {
      middle = file == null
          ? const SizedBox.shrink()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: BookTextView(
                  track: track,
                  guide: guide,
                  file: file,
                  fontSize: 21,
                ),
              ),
            );
    } else if (wide) {
      middle = const SizedBox.shrink();
    } else if (caption == null) {
      middle = _Picture(track: track, guide: guide, fit: BoxFit.contain);
    } else {
      // Its own place for each, so that a longer line never moves the picture.
      middle = Column(children: [
        AspectRatio(
          aspectRatio: 7 / 4,
          child: _Picture(track: track, guide: guide, fit: BoxFit.contain),
        ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: caption,
            ),
          ),
        ),
      ]);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (picture) ...[
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
            child: _Picture(track: track, guide: guide, fit: BoxFit.cover),
          ),
          if (wide)
            _Picture(track: track, guide: guide, fit: BoxFit.contain)
          else
            const ColoredBox(color: Colors.black54),
        ],
        Column(children: [
          SafeArea(
            bottom: false,
            child: _Choices(guide: guide, parts: _parts, onToggle: _toggle),
          ),
          Expanded(child: middle),
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black87],
                stops: [0, .35],
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                child: Column(children: [
                  if (wide && caption != null || faces != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: size.height * .4),
                      child: SingleChildScrollView(
                        child: wide && caption != null
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (faces != null) ...[
                                    Flexible(flex: 2, child: faces),
                                    const SizedBox(width: 24),
                                  ],
                                  Flexible(
                                    flex: 5,
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 900),
                                      child: caption,
                                    ),
                                  ),
                                ],
                              )
                            : Center(child: faces),
                      ),
                    ),
                  const SizedBox(height: 8),
                  _Controls(track: track, wide: wide),
                ]),
              ),
            ),
          ),
        ]),
      ],
    );
  }
}

/// The scene being told.
class _Picture extends StatelessWidget {
  const _Picture({required this.track, required this.guide, required this.fit});
  final MusicTrack track;
  final BookGuide guide;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => HeardSoFar(
        track: track,
        guide: guide,
        builder: (view) {
          final scene = view.scenes.firstOrNull;
          return scene == null
              ? const SizedBox.shrink()
              : BookSceneImage(
                  track: track,
                  image: scene.image,
                  fit: fit,
                  placeholder: const SizedBox.expand(),
                );
        },
      );
}

/// What to show, and the way out.
class _Choices extends StatelessWidget {
  const _Choices({
    required this.guide,
    required this.parts,
    required this.onToggle,
  });
  final BookGuide guide;
  final Set<SlideshowPart> parts;
  final ValueChanged<SlideshowPart> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      child: Row(children: [
        Expanded(
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (part, label) in [
              if (guide.scenes.isNotEmpty)
                (SlideshowPart.picture, l10n.slideshowPicture),
              (SlideshowPart.characters, l10n.guideCharacters),
              if (guide.text != null) (SlideshowPart.text, l10n.guideText),
            ])
              FilterChip(
                label: Text(label),
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                backgroundColor: Colors.black54,
                selectedColor: colors.secondaryContainer,
                selected: parts.contains(part),
                onSelected: (_) => onToggle(part),
              ),
          ]),
        ),
        IconButton.filledTonal(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          style: IconButton.styleFrom(backgroundColor: Colors.black54),
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
      ]),
    );
  }
}

/// The player, always in sight: one row on a wide screen, two otherwise.
class _Controls extends StatelessWidget {
  const _Controls({required this.track, required this.wide});
  final MusicTrack track;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final player = context.watch<PlayerProvider>();
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: l10n.rewind30,
          onPressed: () => player.skipBy(const Duration(seconds: -30)),
          icon: const Icon(Icons.replay_30_rounded),
        ),
        IconButton(
          tooltip: l10n.previousChapter,
          onPressed: player.previousChapter,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: LoadingRing(
            loading: player.loading,
            size: 42,
            color: Theme.of(context).colorScheme.onPrimary,
            child: IconButton.filled(
              iconSize: 32,
              tooltip: player.playing ? l10n.actionPause : l10n.actionPlay,
              onPressed: player.toggle,
              icon: Icon(
                player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: l10n.nextChapter,
          onPressed: track.chapters.isEmpty && !player.hasNext
              ? null
              : player.nextChapter,
          icon: const Icon(Icons.skip_next_rounded),
        ),
        IconButton(
          tooltip: l10n.forward30,
          onPressed: () => player.skipBy(const Duration(seconds: 30)),
          icon: const Icon(Icons.forward_30_rounded),
        ),
      ],
    );
    final progress = _ChapterProgress(track: track);
    return wide
        ? Row(children: [
            buttons,
            const SizedBox(width: 12),
            Expanded(child: progress),
            const SizedBox(width: 12),
            SpeedButton(player: player),
          ])
        : Column(children: [progress, buttons]);
  }
}

class _ChapterProgress extends StatefulWidget {
  const _ChapterProgress({required this.track});
  final MusicTrack track;

  @override
  State<_ChapterProgress> createState() => _ChapterProgressState();
}

class _ChapterProgressState extends State<_ChapterProgress> {
  /// Where the thumb is held, in milliseconds of the book.
  double? _held;

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final player = context.read<PlayerProvider>();
    final colors = Theme.of(context).colorScheme;
    return ValueListenableBuilder<Duration>(
      valueListenable: player.positionListenable,
      builder: (context, position, _) {
        final total = player.duration > Duration.zero
            ? player.duration.inMilliseconds
            : track.durationMs ?? 0;
        final at = position.inMilliseconds;
        final chapter = track.chapterIndexAt(at);
        final bounds = chapter < 0
            ? (start: 0, end: total)
            : track.chapterBoundsAt(at, total);
        final (start, end) = (bounds.start.toDouble(), bounds.end.toDouble());
        if (end <= start) return const SizedBox(height: 48);
        final shown = (_held ?? at.toDouble()).clamp(start, end);
        Widget time(double ms) => Text(
              formatTime(Duration(milliseconds: ms.round())),
              style: TextStyle(
                color: colors.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            );
        return Row(children: [
          time(shown - start),
          Expanded(
            child: Slider(
              value: shown,
              min: start,
              max: end,
              label: chapter < 0
                  ? null
                  : context.l10n
                      .chapterPosition(chapter + 1, track.chapters.length),
              onChanged: (value) => setState(() => _held = value),
              onChangeEnd: (value) {
                setState(() => _held = null);
                player.seek(Duration(milliseconds: value.round()));
              },
            ),
          ),
          time(end - start),
        ]);
      },
    );
  }
}
