import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import '../models/music_track.dart';

/// "Chapter 12 · 4:05": a place in a book, told the way the player shows it.
String bookTime(BuildContext context, MusicTrack track, int positionMs) {
  final chapter = track.chapterIndexAt(positionMs);
  final start = chapter < 0 ? 0 : track.chapters[chapter].startMs;
  final at = Duration(milliseconds: positionMs - start);
  String two(int value) => value.toString().padLeft(2, '0');
  final minutes = at.inMinutes.remainder(60);
  final seconds = two(at.inSeconds.remainder(60));
  final time = at.inHours == 0
      ? '$minutes:$seconds'
      : '${at.inHours}:${two(minutes)}:$seconds';
  return chapter < 0
      ? time
      : '${context.l10n.chapterDefault(chapter + 1)} · $time';
}
