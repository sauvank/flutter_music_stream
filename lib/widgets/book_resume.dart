import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/book_guide.dart';
import '../models/music_track.dart';
import '../providers/book_guide_provider.dart';
import '../providers/player_provider.dart';
import 'book_time.dart';
import 'heard_so_far.dart';

/// What helps to find the thread of an audiobook again: a way back to where
/// the sleep timer was started, and after days away, the last chapter's recap.
class BookResumeCards extends StatelessWidget {
  const BookResumeCards({super.key, required this.track});
  final MusicTrack track;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final player = context.watch<PlayerProvider>();
    final slept = player.sleepReturn;
    final away = player.comeback;
    final guide = context.watch<BookGuideProvider>().guideOf(track);
    return Column(
      children: [
        if (slept != null)
          _ResumeCard(
            icon: Icons.bedtime_rounded,
            title: l10n.sleepReturnTitle,
            text: l10n.sleepReturnText(
                bookTime(context, slept.track, slept.position.inMilliseconds)),
            action: l10n.sleepReturnAction,
            onAction: player.returnFromSleep,
            onClose: player.dismissSleepReturn,
          ),
        if (away != null && guide != null && guide.recaps.isNotEmpty)
          HeardSoFar(
            track: track,
            guide: guide,
            builder: (view) => view.recaps.isEmpty
                ? const SizedBox.shrink()
                : _ResumeCard(
                    icon: Icons.history_edu_rounded,
                    title: l10n.previouslyTitle,
                    text: l10n.previouslyText(away.inDays),
                    action: l10n.previouslyAction,
                    onAction: () => _showRecap(context, view),
                    onClose: player.dismissComeback,
                  ),
          ),
      ],
    );
  }

  Future<void> _showRecap(BuildContext context, BookGuideView view) =>
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.previouslyTitle),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Text(
                view.recaps.first.text,
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(height: 1.5),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(MaterialLocalizations.of(context).closeButtonLabel),
            ),
          ],
        ),
      );
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.action,
    required this.onAction,
    required this.onClose,
  });
  final IconData icon;
  final String title;
  final String text;
  final String action;
  final VoidCallback onAction;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, size: 20, color: colors.onSecondaryContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.titleSmall?.copyWith(
                      color: colors.onSecondaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  iconSize: 18,
                  visualDensity: VisualDensity.compact,
                  color: colors.onSecondaryContainer,
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
                ),
              ]),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(
                  text,
                  style: theme.bodyMedium
                      ?.copyWith(color: colors.onSecondaryContainer),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(onPressed: onAction, child: Text(action)),
            ],
          ),
        ),
      ),
    );
  }
}
