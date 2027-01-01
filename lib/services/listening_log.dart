import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Where a book was when the sleep timer was started, to go back there.
class SleepStart {
  const SleepStart({
    required this.trackId,
    required this.position,
    this.pausedAt,
  });

  final String trackId;
  final Duration position;

  /// Where the timer paused the book; null until it does.
  final Duration? pausedAt;

  Map<String, Object?> toJson() => {
        'track': trackId,
        'positionMs': position.inMilliseconds,
        if (pausedAt != null) 'pausedMs': pausedAt!.inMilliseconds,
      };

  static SleepStart? fromJson(Object? json) {
    if (json is! Map) return null;
    final pausedMs = json['pausedMs'] as int?;
    return SleepStart(
      trackId: json['track'] as String,
      position: Duration(milliseconds: json['positionMs'] as int),
      pausedAt: pausedMs == null ? null : Duration(milliseconds: pausedMs),
    );
  }
}

/// When each audiobook was last heard on this device, and the last sleep
/// timer. Kept across launches: books are resumed the next morning.
class ListeningLog {
  ListeningLog([this._preferences]) {
    final saved = _preferences?.getString(_key);
    if (saved == null) return;
    try {
      final json = jsonDecode(saved) as Map<String, Object?>;
      for (final entry in (json['heard']! as Map).entries) {
        _heard[entry.key as String] =
            DateTime.fromMillisecondsSinceEpoch(entry.value as int);
      }
      _sleep = SleepStart.fromJson(json['sleep']);
    } catch (_) {
      // Only comfort is lost.
    }
  }

  static Future<ListeningLog> open() async =>
      ListeningLog(await SharedPreferences.getInstance());

  static const _key = 'listening_log_v1';
  static const _kept = 50;

  /// In memory only without them.
  final SharedPreferences? _preferences;
  final _heard = <String, DateTime>{};
  SleepStart? _sleep;

  DateTime? heardAt(String trackId) => _heard[trackId];

  void heard(String trackId, DateTime at) {
    // Oldest first.
    _heard.remove(trackId);
    _heard[trackId] = at;
    if (_heard.length > _kept) _heard.remove(_heard.keys.first);
    _save();
  }

  SleepStart? get sleep => _sleep;
  set sleep(SleepStart? value) {
    if (value == null && _sleep == null) return;
    _sleep = value;
    _save();
  }

  void _save() => unawaited(_preferences?.setString(
      _key,
      jsonEncode({
        'heard': {
          for (final entry in _heard.entries)
            entry.key: entry.value.millisecondsSinceEpoch,
        },
        if (_sleep != null) 'sleep': _sleep!.toJson(),
      })));
}
