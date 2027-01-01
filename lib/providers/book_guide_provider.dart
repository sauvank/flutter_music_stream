import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/book_guide.dart';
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
  bool _disposed = false;

  /// The guide of [track] once found; null meanwhile, or without one.
  BookGuide? guideOf(MusicTrack? track) {
    if (track == null || !track.isAudiobook) return null;
    final address = BookGuideService.addressOf(track);
    if (address == null) return null;
    if (!_guides.containsKey(address)) unawaited(_load(address));
    return _guides[address];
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
