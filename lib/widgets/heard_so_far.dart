import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/book_guide.dart';
import '../models/music_track.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';

/// Rebuilds when the position reaches something new, not on every tick.
class HeardSoFar extends StatelessWidget {
  const HeardSoFar({
    super.key,
    required this.track,
    required this.guide,
    required this.builder,
  });
  final MusicTrack track;
  final BookGuide guide;
  final Widget Function(BookGuideView view) builder;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    // A book not opened yet stands at 0:00: its bookmark tells better.
    final bookmark = context.select<LibraryProvider, int>(
        (library) => (library.trackById(track.id) ?? track).lastPositionMs);
    int? revision;
    Widget? shown;
    return ValueListenableBuilder<Duration>(
      valueListenable: player.positionListenable,
      builder: (context, position, _) {
        final heard =
            position > Duration.zero ? position.inMilliseconds : bookmark;
        final now = guide.revisionAt(heard);
        if (shown == null || now != revision) {
          revision = now;
          shown = builder(guide.at(heard));
        }
        return shown!;
      },
    );
  }
}
