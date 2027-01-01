import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/providers/bookmark_provider.dart';
import 'package:music_reader_app/services/listening_log.dart';
import 'package:music_reader_app/services/sync/sync_payload.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('bookmarks are kept in listening order', () async {
    final bookmarks = BookmarkProvider();
    await bookmarks.add('b', 9000, note: ' late ');
    await bookmarks.add('b', 1000);
    await bookmarks.add('other', 5);
    final again = BookmarkProvider();
    await again.load();
    expect([for (final item in again.of('b')) (item.positionMs, item.note)],
        [(1000, ''), (9000, 'late')]);
  });

  test('notes and deletions travel between devices', () async {
    final (phone, pc) = (BookmarkProvider(), BookmarkProvider());
    Future<void> sync() async {
      final merged = SyncPayload.fromJson(SyncPayload.merge(
              SyncPayload(bookmarks: phone.snapshot),
              SyncPayload(bookmarks: pc.snapshot))
          .toJson());
      await phone.applySync(merged.bookmarks);
      await pc.applySync(merged.bookmarks);
    }

    await phone.add('b', 1000);
    await pc.add('b', 2000);
    await sync();
    expect(phone.of('b'), hasLength(2));

    await pc.setNote(pc.of('b').first, 'note');
    await sync();
    expect(phone.of('b').first.note, 'note');

    await phone.remove(phone.of('b').first);
    await sync();
    expect(pc.of('b').single.positionMs, 2000);
    await sync();
    expect(phone.of('b').single.positionMs, 2000);
  });

  test('the listening log survives a launch', () async {
    final at = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    (await ListeningLog.open())
      ..heard('b', at)
      ..sleep = const SleepStart(
        trackId: 'b',
        position: Duration(minutes: 3),
        pausedAt: Duration(minutes: 33),
      );
    final again = await ListeningLog.open();
    expect(again.heardAt('b'), at);
    expect(again.sleep?.position, const Duration(minutes: 3));
    expect(again.sleep?.pausedAt, const Duration(minutes: 33));
  });
}
