import 'package:flutter/material.dart';

/// Rings a play button while the file or the server has yet to answer.
///
/// The button stays usable, to give up waiting. The ring fades in late, so
/// that a local file, which opens at once, does not make it flash.
class LoadingRing extends StatelessWidget {
  const LoadingRing({
    super.key,
    required this.loading,
    required this.size,
    required this.child,
    this.color,
  });

  final bool loading;

  /// Diameter of the ring.
  final double size;
  final Color? color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
        alignment: Alignment.center,
        children: [
          child,
          if (loading)
            IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 300),
                curve: const Interval(.5, 1),
                builder: (context, opacity, ring) =>
                    Opacity(opacity: opacity, child: ring),
                child: SizedBox.square(
                  dimension: size,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: color,
                  ),
                ),
              ),
            ),
        ],
      );
}
