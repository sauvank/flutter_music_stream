import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/book_guide.dart';
import '../models/book_text.dart';
import '../models/music_track.dart';
import '../services/book_guide_service.dart';

/// Guides of the audiobooks played since launch, looked up on first use.
class BookGuideProvider extends ChangeNotifier {
  BookGuideProvider({
    required this.headersFor,
    this.prepare,
    BookGuideService? service,
  }) : _service = service ?? BookGuideService();

  /// What the server of an address asks for.
  final Map<String, String> Function(Uri uri) headersFor;

  /// Runs before the first request, to read the saved passwords.
  final Future<void> Function()? prepare;
  final BookGuideService _service;
  final Map<Uri, BookGuide?> _guides = {};
  final Map<Uri, DateTime> _failures = {};
  final Set<Uri> _loading = {};

  /// Last pictures shown, oldest first.
  final Map<Uri, Future<Uint8List>> _scenes = {};
  final Map<Uri, Future<BookText>> _texts = {};
  bool _disposed = false;

  /// The guide of [track] once found; null meanwhile, or without one.
  BookGuide? guideOf(MusicTrack? track) {
    if (track == null || !track.isAudiobook) return null;
    final address = BookGuideService.addressOf(track);
    if (address == null) return null;
    if (!_guides.containsKey(address)) unawaited(_load(address));
    return _guides[address];
  }

  /// A picture of the guide of [track]; fails when it cannot be had.
  Future<Uint8List> scene(MusicTrack track, String image) {
    final guide = BookGuideService.addressOf(track);
    final address =
        guide == null ? null : BookGuideService.sceneAddress(guide, image);
    if (address == null) return Future.error(ArgumentError.value(image));
    final known = _scenes.remove(address);
    if (known != null) return _scenes[address] = known;
    if (_scenes.length >= 24) _scenes.remove(_scenes.keys.first);
    return _scenes[address] = _scene(address);
  }

  /// The words of [track], from the [file] its guide names.
  Future<BookText> text(MusicTrack track, String file) {
    final guide = BookGuideService.addressOf(track);
    final address =
        guide == null ? null : BookGuideService.textAddress(guide, file);
    if (address == null) return Future.error(ArgumentError.value(file));
    return _texts[address] ??= _text(address);
  }

  Future<BookText> _text(Uri address) async {
    try {
      await prepare?.call();
      final bytes = await _service.scene(address, headers: headersFor(address));
      return await compute(BookText.parse, utf8.decode(bytes));
    } catch (_) {
      unawaited(_texts.remove(address));
      rethrow;
    }
  }

  Future<Uint8List> _scene(Uri address) async {
    try {
      await prepare?.call();
      return await _service.scene(address, headers: headersFor(address));
    } catch (_) {
      // Asked again next time it is shown.
      unawaited(_scenes.remove(address));
      rethrow;
    }
  }

  Future<void> _load(Uri address) async {
    final failed = _failures[address];
    if (failed != null &&
        DateTime.now().difference(failed) < const Duration(minutes: 1)) {
      return;
    }
    if (!_loading.add(address)) return;
    try {
      await prepare?.call();
      _guides[address] =
          await _service.load(address, headers: headersFor(address));
      if (!_disposed && _guides[address] != null) notifyListeners();
    } catch (error) {
      _failures[address] = DateTime.now();
      debugPrint('Book guide unavailable: ${error.runtimeType}');
    } finally {
      _loading.remove(address);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
