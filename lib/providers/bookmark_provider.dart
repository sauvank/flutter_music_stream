import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/book_bookmark.dart';

/// Bookmarks the user places in audiobooks, saved here and synced.
class BookmarkProvider extends ChangeNotifier {
  static const _key = 'book_bookmarks_v1';

  var _items = <String, BookBookmark>{};

  /// Everything, deletions included, for the sync.
  Map<String, BookBookmark> get snapshot => Map.unmodifiable(_items);

  Future<void> load() async {
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    if (saved == null) return;
    _items = {
      for (final item in jsonDecode(saved) as List<Object?>)
        ...() {
          final bookmark =
              BookBookmark.fromJson((item! as Map).cast<String, Object?>());
          return {bookmark.id: bookmark};
        }(),
    };
    notifyListeners();
  }

  /// Those of a book, in listening order.
  List<BookBookmark> of(String trackId) => [
        for (final item in _items.values)
          if (item.trackId == trackId && !item.deleted) item,
      ]..sort((a, b) => a.positionMs.compareTo(b.positionMs));

  Future<void> add(String trackId, int positionMs, {String note = ''}) {
    final random = Random.secure();
    final id = [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    return _put(BookBookmark(
      id: id,
      trackId: trackId,
      positionMs: positionMs,
      note: note.trim(),
      updatedAt: DateTime.now().toUtc(),
    ));
  }

  Future<void> setNote(BookBookmark bookmark, String note) => _put(BookBookmark(
        id: bookmark.id,
        trackId: bookmark.trackId,
        positionMs: bookmark.positionMs,
        note: note.trim(),
        updatedAt: _after(bookmark),
      ));

  Future<void> remove(BookBookmark bookmark) => _put(BookBookmark(
        id: bookmark.id,
        trackId: bookmark.trackId,
        positionMs: bookmark.positionMs,
        updatedAt: _after(bookmark),
        deleted: true,
      ));

  /// Takes in what the other devices did.
  Future<void> applySync(Map<String, BookBookmark> remote) async {
    final merged = BookBookmark.merge(_items, remote);
    if (_encode(merged) == _encode(_items)) return;
    _items = merged;
    await _save();
  }

  /// Later than the version replaced, even if its device's clock runs fast.
  static DateTime _after(BookBookmark bookmark) {
    final now = DateTime.now().toUtc();
    final next = bookmark.updatedAt.add(const Duration(milliseconds: 1));
    return now.isAfter(next) ? now : next;
  }

  Future<void> _put(BookBookmark bookmark) {
    _items = {..._items, bookmark.id: bookmark};
    return _save();
  }

  static String _encode(Map<String, BookBookmark> items) => jsonEncode([
        for (final id in items.keys.toList()..sort()) items[id]!.toJson(),
      ]);

  Future<void> _save() async {
    notifyListeners();
    await (await SharedPreferences.getInstance())
        .setString(_key, _encode(_items));
  }
}
