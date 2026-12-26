import 'dart:io';

import 'package:flutter/material.dart';

/// Builds with the color scheme drawn from an artwork, or null while it is
/// being extracted and when there is no readable artwork.
class ArtworkScheme extends StatefulWidget {
  const ArtworkScheme({
    super.key,
    required this.artworkUri,
    required this.builder,
    this.faithful = false,
  });

  final String? artworkUri;

  /// Keeps the artwork's own saturation instead of softening it.
  final bool faithful;
  final Widget Function(BuildContext context, ColorScheme? scheme) builder;

  @override
  State<ArtworkScheme> createState() => _ArtworkSchemeState();
}

class _ArtworkSchemeState extends State<ArtworkScheme> {
  // Extraction takes a few dozen milliseconds; replays reuse the result.
  static final _cache = <String, ColorScheme>{};
  ColorScheme? _scheme;
  String? _key;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(ArtworkScheme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artworkUri != widget.artworkUri) _resolve();
  }

  Future<void> _resolve() async {
    final uri = widget.artworkUri;
    final brightness = Theme.of(context).brightness;
    final key = uri == null ? null : '$uri|${brightness.name}|${widget.faithful}';
    if (key == _key) return;
    _key = key;
    if (uri == null || key == null) {
      _scheme = null;
      return;
    }
    final cached = _cache[key];
    if (cached != null) {
      _scheme = cached;
      return;
    }
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: ResizeImage(
          FileImage(File.fromUri(Uri.parse(uri))),
          width: 96,
          height: 96,
        ),
        brightness: brightness,
        dynamicSchemeVariant: widget.faithful
            ? DynamicSchemeVariant.fidelity
            : DynamicSchemeVariant.tonalSpot,
      );
      if (_cache.length >= 64) _cache.remove(_cache.keys.first);
      _cache[key] = scheme;
      if (mounted && _key == key) setState(() => _scheme = scheme);
    } catch (_) {
      // Unreadable artwork keeps the app colors.
      if (mounted && _key == key) setState(() => _scheme = null);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _scheme);
}
