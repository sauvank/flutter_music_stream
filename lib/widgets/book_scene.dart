import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/book_guide.dart';
import '../models/music_track.dart';
import '../providers/book_guide_provider.dart';
import 'heard_so_far.dart';

/// The scene being told, in place of the cover of an audiobook whose guide
/// has pictures. [child], the cover, stays for everything else.
class BookSceneCover extends StatelessWidget {
  const BookSceneCover({super.key, required this.track, required this.child});
  final MusicTrack track;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final guide = context.watch<BookGuideProvider>().guideOf(track);
    if (guide == null || guide.scenes.isEmpty) return child;
    return HeardSoFar(
      track: track,
      guide: guide,
      builder: (view) {
        final scene = view.scenes.firstOrNull;
        if (scene == null) return child;
        return GestureDetector(
          onTap: () => showBookScenes(context, track, view.scenes, 0),
          // Wide pictures in a square: a blurred copy fills what is left.
          child: Stack(
            fit: StackFit.expand,
            children: [
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: BookSceneImage(
                  track: track,
                  scene: scene,
                  placeholder: child,
                ),
              ),
              BookSceneImage(
                track: track,
                scene: scene,
                fit: BoxFit.contain,
                placeholder: child,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One picture of the guide; [placeholder] until it is there, or without it.
class BookSceneImage extends StatefulWidget {
  const BookSceneImage({
    super.key,
    required this.track,
    required this.scene,
    required this.placeholder,
    this.fit = BoxFit.cover,
  });
  final MusicTrack track;
  final GuideScene scene;
  final Widget placeholder;
  final BoxFit fit;

  @override
  State<BookSceneImage> createState() => _BookSceneImageState();
}

class _BookSceneImageState extends State<BookSceneImage> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(BookSceneImage old) {
    super.didUpdateWidget(old);
    if (old.scene.image != widget.scene.image ||
        old.track.id != widget.track.id) {
      _load();
    }
  }

  Future<void> _load() async {
    final (track, image) = (widget.track, widget.scene.image);
    Uint8List? bytes;
    try {
      bytes = await context.read<BookGuideProvider>().scene(track, image);
    } catch (error) {
      debugPrint('Book scene unavailable: ${error.runtimeType}');
    }
    // Another scene may have come up meanwhile. Until then the previous one
    // stays: no flash of the cover between two pictures.
    if (!mounted ||
        image != widget.scene.image ||
        track.id != widget.track.id) {
      return;
    }
    setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [...previous, if (current != null) current],
      ),
      child: bytes == null
          ? widget.placeholder
          : Image.memory(
              bytes,
              key: ObjectKey(bytes),
              fit: widget.fit,
              excludeFromSemantics: true,
              errorBuilder: (_, __, ___) => widget.placeholder,
            ),
    );
  }
}

/// [scenes] full screen, most recent first, opened on [index]. Holds only
/// what was given: nothing beyond the position can be swiped to.
Future<void> showBookScenes(
  BuildContext context,
  MusicTrack track,
  List<GuideScene> scenes,
  int index,
) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) =>
            _ScenesViewer(track: track, scenes: scenes, index: index),
      ),
    );

class _ScenesViewer extends StatefulWidget {
  const _ScenesViewer({
    required this.track,
    required this.scenes,
    required this.index,
  });
  final MusicTrack track;
  final List<GuideScene> scenes;
  final int index;

  @override
  State<_ScenesViewer> createState() => _ScenesViewerState();
}

class _ScenesViewerState extends State<_ScenesViewer> {
  late final _pages = PageController(initialPage: widget.index);
  late int _index = widget.index;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int index) => _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget arrow(IconData icon, String label, int index) => IconButton(
          tooltip: label,
          iconSize: 32,
          color: Colors.white,
          disabledColor: Colors.white24,
          onPressed: index < 0 || index >= widget.scenes.length
              ? null
              : () => _go(index),
          icon: Icon(icon),
        );
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Earlier scenes lie to the left, as in a book.
            PageView.builder(
              controller: _pages,
              reverse: true,
              itemCount: widget.scenes.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) => BookSceneImage(
                track: widget.track,
                scene: widget.scenes[index],
                fit: BoxFit.contain,
                placeholder: const SizedBox.shrink(),
              ),
            ),
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                color: Colors.white,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  arrow(Icons.chevron_left_rounded, l10n.guideSceneEarlier,
                      _index + 1),
                  arrow(Icons.chevron_right_rounded, l10n.guideSceneLater,
                      _index - 1),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
