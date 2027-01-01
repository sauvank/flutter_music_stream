import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/book_bookmark.dart';
import '../models/music_track.dart';
import '../providers/book_guide_provider.dart';
import '../providers/bookmark_provider.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import 'book_scene.dart';
import 'book_time.dart';

Future<void> showBookBookmarksSheet(BuildContext context, MusicTrack track) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .8,
        child: _Bookmarks(track: track),
      ),
    );

/// Bookmarks of an audiobook, each with its note and the scene of its moment.
class _Bookmarks extends StatelessWidget {
  const _Bookmarks({required this.track});
  final MusicTrack track;

  Future<void> _add(BuildContext context) async {
    final bookmarks = context.read<BookmarkProvider>();
    final library = context.read<LibraryProvider>();
    // Read before the note is typed: the book may go on meanwhile.
    final position = context.read<PlayerProvider>().position.inMilliseconds;
    final at = position > 0
        ? position
        : (library.trackById(track.id) ?? track).lastPositionMs;
    final note = await _askNote(context, '');
    if (note != null) await bookmarks.add(track.id, at, note: note);
  }

  Future<void> _edit(BuildContext context, BookBookmark bookmark) async {
    final bookmarks = context.read<BookmarkProvider>();
    final note = await _askNote(context, bookmark.note);
    if (note != null) await bookmarks.setNote(bookmark, note);
  }

  static Future<String?> _askNote(BuildContext context, String note) =>
      showDialog<String>(
        context: context,
        builder: (_) => _NoteDialog(note: note),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final items = context.watch<BookmarkProvider>().of(track.id);
    final guide = context.watch<BookGuideProvider>().guideOf(track);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(l10n.bookmarks,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              FilledButton.icon(
                onPressed: () => _add(context),
                icon: const Icon(Icons.bookmark_add_rounded),
                label: Text(l10n.bookmarkAdd),
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(l10n.bookmarksEmpty, textAlign: TextAlign.center),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final scene =
                        guide?.at(item.positionMs).scenes.firstOrNull?.image;
                    final time = bookTime(context, track, item.positionMs);
                    final blank = ColoredBox(
                      color: theme.colorScheme.secondaryContainer,
                      child: const Icon(Icons.bookmark_rounded),
                    );
                    return ListTile(
                      key: ValueKey(item.id),
                      onTap: () {
                        context
                            .read<PlayerProvider>()
                            .seek(Duration(milliseconds: item.positionMs));
                        Navigator.of(context).pop();
                      },
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 84,
                          height: 48,
                          child: scene == null
                              ? blank
                              : BookSceneImage(
                                  track: track,
                                  image: scene,
                                  placeholder: blank,
                                ),
                        ),
                      ),
                      title: Text(item.note.isEmpty ? time : item.note),
                      subtitle: item.note.isEmpty ? null : Text(time),
                      trailing: PopupMenuButton<VoidCallback>(
                        onSelected: (action) => action(),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: () => _edit(context, item),
                            child: Text(l10n.bookmarkEditNote),
                          ),
                          PopupMenuItem(
                            value: () =>
                                context.read<BookmarkProvider>().remove(item),
                            child: Text(l10n.bookmarkDelete),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.note});
  final String note;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final labels = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.bookmarkNote),
      content: TextField(
        controller: _note,
        autofocus: true,
        minLines: 1,
        maxLines: 5,
        maxLength: 500,
        decoration: InputDecoration(hintText: l10n.bookmarkNoteHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(labels.cancelButtonLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_note.text),
          child: Text(labels.saveButtonLabel),
        ),
      ],
    );
  }
}
