import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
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
    this.servers,
    BookGuideService? service,
  }) : _service = service ?? BookGuideService();

  /// What the server of an address asks for.
  final Map<String, String> Function(Uri uri) headersFor;

  /// Runs before the first request, to read the saved passwords.
  final Future<void> Function()? prepare;

  /// The folders of the saved servers, where a book is looked up by its
  /// fingerprint.
  final List<Uri> Function()? servers;
  final BookGuideService _service;

  /// By track id; without a guide once the servers said there is none.
  final Map<String, ({Uri address, BookGuide guide})?> _guides = {};
  final Map<String, DateTime> _failures = {};
  final Set<String> _loading = {};

  /// Last pictures shown, oldest first.
  final Map<Uri, Future<Uint8List>> _scenes = {};
  final Map<Uri, Future<BookText>> _texts = {};
  bool _disposed = false;

  /// The guide of [track] once found; null meanwhile, or without one.
  BookGuide? guideOf(MusicTrack? track) {
    if (track == null || !track.isAudiobook) return null;
    if (!_guides.containsKey(track.id)) unawaited(_load(track));
    return _guides[track.id]?.guide;
  }

  /// Where the guide of [track] was found, or would be beside the book.
  Uri? _addressOf(MusicTrack track) =>
      _guides[track.id]?.address ?? BookGuideService.addressOf(track);

  /// A picture of the guide of [track]; fails when it cannot be had.
  Future<Uint8List> scene(MusicTrack track, String image) {
    final guide = _addressOf(track);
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
    final guide = _addressOf(track);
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

  Future<void> _load(MusicTrack track) async {
    final id = track.id;
    final failed = _failures[id];
    if (failed != null &&
        DateTime.now().difference(failed) < const Duration(minutes: 1)) {
      return;
    }
    if (!_loading.add(id)) return;
    try {
      await prepare?.call();
      var unsure = false;
      await for (final address in _candidates(track, () => unsure = true)) {
        try {
          final guide =
              await _service.load(address, headers: headersFor(address));
          if (guide == null) continue;
          _guides[id] = (address: address, guide: guide);
          if (!_disposed) notifyListeners();
          return;
        } catch (error) {
          unsure = true;
          _report(error);
        }
      }
      if (unsure) {
        _failures[id] = DateTime.now();
      } else {
        _guides[id] = null;
      }
    } catch (error) {
      _failures[id] = DateTime.now();
      _report(error);
    } finally {
      _loading.remove(id);
    }
  }

  /// Where to look for the guide of [track]: first by the fingerprint of its
  /// file, which holds wherever the copy came from, then beside the address it
  /// was copied from. [onFailure] tells of a server that could not answer.
  Stream<Uri> _candidates(MusicTrack track, void Function() onFailure) async* {
    if (_fingerprint.hasMatch(track.id)) {
      for (final root in servers?.call() ?? const <Uri>[]) {
        Uri? address;
        try {
          address = (await _service.index(root,
              headers: headersFor(BookGuideService.indexOf(root))))[track.id];
        } catch (error) {
          onFailure();
          _report(error);
        }
        if (address != null) yield address;
      }
    }
    final beside = BookGuideService.addressOf(track);
    if (beside != null) yield beside;
  }

  /// Copies are known by the SHA-256 of their content, streams are not.
  static final _fingerprint = RegExp(r'^[0-9a-f]{64}$');

  /// Without the address: it tells where the music of the user is.
  static void _report(Object error) => debugPrint(
      'Book guide unavailable: ${error is DioException ? '${error.type.name} '
          '${error.response?.statusCode ?? ''}' : error.runtimeType}');

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
