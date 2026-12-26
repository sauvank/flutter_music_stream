import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'desktop_theme.dart';

/// The gradients standing in for a missing artwork, from the app icon's
/// violet to coral outwards. The same [seed] always gets the same one.
List<Color> seedGradient(String seed) {
  const gradients = [
    [Color(0xFF7C4DFF), Color(0xFFE53E7F)],
    [Color(0xFF4527A0), Color(0xFF2979FF)],
    [Color(0xFFC2185B), Color(0xFFFF7043)],
    [Color(0xFF00695C), Color(0xFF26A69A)],
    [Color(0xFF283593), Color(0xFFAB47BC)],
    [Color(0xFFBF360C), Color(0xFFF9A825)],
  ];
  final hash = seed.codeUnits.fold<int>(0, (value, unit) => value + unit);
  return gradients[hash % gradients.length];
}

/// The light an artwork throws: its colors, without its drawing. Decoding it
/// to a few pixels blurs it once and for all, where a blur filter would be
/// paid again on every frame.
class CoverLight extends StatelessWidget {
  const CoverLight({super.key, this.artworkUri, this.seed = ''});
  final String? artworkUri;
  final String seed;

  @override
  Widget build(BuildContext context) {
    final uri = artworkUri;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: seedGradient(seed),
        ),
      ),
      child: const SizedBox.expand(),
    );
    if (uri == null) return fallback;
    return Image(
      image: ResizeImage(
        FileImage(File.fromUri(Uri.parse(uri))),
        width: 3,
        height: 3,
      ),
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      frameBuilder: (_, child, frame, synchronous) => synchronous
          ? child
          : AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: const Duration(milliseconds: 300),
              child: child,
            ),
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}

/// Behind the whole window: the light of the cover that plays.
class DesktopRoom extends StatelessWidget {
  const DesktopRoom({super.key, required this.artworkUri});
  final String? artworkUri;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: Stack(fit: StackFit.expand, children: [
          // Seen for an instant when a cover is still being read.
          ColoredBox(color: DesktopColors.of(context).desk),
          AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 700),
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, if (current != null) current],
            ),
            child: CoverLight(
              key: ValueKey(artworkUri),
              artworkUri: artworkUri,
            ),
          ),
          ColoredBox(color: DesktopColors.of(context).scrim),
        ]),
      );
}

/// A cover with its record half out of the sleeve; it slides further out
/// while it plays.
class RecordSleeve extends StatelessWidget {
  const RecordSleeve({
    super.key,
    required this.size,
    required this.playing,
    required this.cover,
  });

  /// How much wider than its cover the whole takes.
  static const spread = 1.42;

  final double size;
  final bool playing;
  final Widget Function(double size, double radius) cover;

  @override
  Widget build(BuildContext context) {
    final disc = size * .94;
    final label = disc * .36;
    return SizedBox(
      width: size * spread,
      height: size,
      child: Stack(children: [
        AnimatedPositioned(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 450),
          curve: const Cubic(.23, 1, .32, 1),
          left: size * (playing ? .47 : .3),
          top: (size - disc) / 2,
          child: ExcludeSemantics(
            child: CustomPaint(
              painter: const _RecordPainter(),
              foregroundPainter: const _SpindlePainter(),
              child: SizedBox.square(
                dimension: disc,
                child: Center(child: cover(label, label)),
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(
                color: Color(0x73000000),
                blurRadius: 28,
                offset: Offset(4, 8),
              ),
            ],
          ),
          child: cover(size, 10),
        ),
      ]),
    );
  }
}

class _RecordPainter extends CustomPainter {
  const _RecordPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF131116));
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7
      ..color = const Color(0x17FFFFFF);
    for (var r = radius * .42; r < radius * .97; r += 3) {
      canvas.drawCircle(center, r, groove);
    }
    // The two glints a lamp leaves across the grooves.
    canvas.drawCircle(
      center,
      radius * .98,
      Paint()
        ..shader = const SweepGradient(
          transform: GradientRotation(-math.pi / 5),
          colors: [
            Color(0x00FFFFFF),
            Color(0x38FFFFFF),
            Color(0x00FFFFFF),
            Color(0x00FFFFFF),
            Color(0x26FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0, .09, .2, .5, .6, .72],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_RecordPainter oldDelegate) => false;
}

class _SpindlePainter extends CustomPainter {
  const _SpindlePainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawCircle(
        size.center(Offset.zero),
        size.width * .018,
        Paint()..color = const Color(0xFF131116),
      );

  @override
  bool shouldRepaint(_SpindlePainter oldDelegate) => false;
}
