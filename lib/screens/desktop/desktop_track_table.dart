import 'dart:math' as math;

import 'dart:io' show FileSystemException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/music_track.dart';
import '../../models/remote_audio_entry.dart';
import '../../providers/download_queue_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/server_library.dart';
import '../../providers/server_provider.dart';
import '../../widgets/audiobook_position_gate.dart';
import '../../widgets/track_artwork.dart';
import '../library_screen.dart';
import 'desktop_navigation.dart';
import 'desktop_theme.dart';
import 'desktop_widgets.dart';

enum _Column { title, album, added, duration }

/// Tracks as sortable rows, usable as a sliver. A click selects (with Ctrl
/// or Shift for several), a double click plays, a right click opens the
/// menu, and rows can be dragged onto a playlist of the sidebar.
class DesktopTrackTable extends StatefulWidget {
  const DesktopTrackTable({
    super.key,
    required this.tracks,
    this.playlistId,
    this.albumNumbers = false,
    this.showHeader = true,
    this.onPlayed,
  });

  final List<MusicTrack> tracks;

  /// Set inside a playlist, whose rows can be removed and reordered.
  final String? playlistId;

  /// Inside an album: its own track numbers instead of artwork and album.
  final bool albumNumbers;
  final bool showHeader;
  final VoidCallback? onPlayed;

  @override
  State<DesktopTrackTable> createState() => _DesktopTrackTableState();
}

class _DesktopTrackTableState extends State<DesktopTrackTable> {
  _Column? _sort;
  bool _descending = false;
  List<MusicTrack>? _source;
  List<MusicTrack> _sorted = const [];
  final Set<String> _selected = {};
  String? _anchor;
  String? _lastClicked;
  DateTime _lastClickAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    // The page's play button starts there.
    context.read<PlayerProvider>().prepare(widget.tracks.take(1));
  }

  @override
  void didUpdateWidget(DesktopTrackTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selected.isEmpty || identical(oldWidget.tracks, widget.tracks)) return;
    // Rows that left the list must not stay in a later action.
    _selected.retainAll({for (final track in widget.tracks) track.id});
  }

  List<MusicTrack> get _rows {
    if (identical(_source, widget.tracks)) return _sorted;
    _source = widget.tracks;
    final sort = _sort;
    if (sort == null) return _sorted = widget.tracks;
    final rows = switch (sort) {
      _Column.title =>
        LibraryProvider.sortTracks(widget.tracks, TrackSort.title),
      _Column.album =>
        LibraryProvider.sortTracks(widget.tracks, TrackSort.album),
      _Column.added => List.of(widget.tracks)
        ..sort((a, b) => a.addedAt.compareTo(b.addedAt)),
      _Column.duration => List.of(widget.tracks)
        ..sort((a, b) => (a.durationMs ?? 0).compareTo(b.durationMs ?? 0)),
    };
    return _sorted = _descending ? rows.reversed.toList() : rows;
  }

  /// Ascending, descending, then back to the list's own order.
  void _sortBy(_Column column) => setState(() {
        if (_sort != column) {
          _sort = column;
          _descending = false;
        } else if (!_descending) {
          _descending = true;
        } else {
          _sort = null;
          _descending = false;
        }
        _source = null;
      });

  /// Told apart by hand: a double tap recognizer would hold back every
  /// click, on the row and on its buttons, while waiting for a second one.
  void _click(MusicTrack track) {
    final now = DateTime.now();
    final again = _lastClicked == track.id &&
        now.difference(_lastClickAt) < const Duration(milliseconds: 400);
    _lastClicked = again ? null : track.id;
    _lastClickAt = now;
    if (again) {
      _play(track);
    } else {
      _select(track);
    }
  }

  void _select(MusicTrack track) {
    final keys = HardwareKeyboard.instance;
    final rows = _rows;
    setState(() {
      if (keys.isControlPressed || keys.isMetaPressed) {
        if (!_selected.remove(track.id)) _selected.add(track.id);
        _anchor = track.id;
        return;
      }
      final from = rows.indexWhere((item) => item.id == _anchor);
      final to = rows.indexWhere((item) => item.id == track.id);
      _selected.clear();
      if (keys.isShiftPressed && from >= 0 && to >= 0) {
        for (var i = from < to ? from : to; i <= (from < to ? to : from); i++) {
          _selected.add(rows[i].id);
        }
      } else {
        _selected.add(track.id);
        _anchor = track.id;
      }
    });
  }

  /// The selection when [track] belongs to it, otherwise [track] alone.
  List<MusicTrack> _targets(MusicTrack track) => _selected.contains(track.id)
      ? _rows.where((item) => _selected.contains(item.id)).toList()
      : [track];

  void _play(MusicTrack track) {
    playWithPositionCheck(context, track, _rows);
    widget.onPlayed?.call();
  }

  Future<void> _menu(MusicTrack track, Offset position) async {
    if (!_selected.contains(track.id)) {
      setState(() {
        _selected
          ..clear()
          ..add(track.id);
        _anchor = track.id;
      });
    }
    await showTrackMenu(
      context,
      position: position,
      tracks: _targets(track),
      playlistId: widget.playlistId,
    );
  }

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.crossAxisExtent;
          final rows = _rows;
          // Two lines of text, which may be enlarged.
          final rowHeight =
              math.max(56.0, 12 + MediaQuery.textScalerOf(context).scale(42));
          final columns = _Columns(
            album: !widget.albumNumbers && width >= 640,
            added: width >= 860,
          );
          final reorderable =
              widget.playlistId != null && _sort == null && rows.length > 1;
          Widget row(BuildContext context, int index) => _Row(
                key: ValueKey(rows[index].id),
                track: rows[index],
                index: index,
                columns: columns,
                albumNumbers: widget.albumNumbers,
                reorderable: reorderable,
                selected: _selected.contains(rows[index].id),
                targets: () => _targets(rows[index]),
                onClick: () => _click(rows[index]),
                onPlay: () => _play(rows[index]),
                onMenu: (position) => _menu(rows[index], position),
              );
          return SliverMainAxisGroup(slivers: [
            if (widget.showHeader)
              SliverPersistentHeader(
                pinned: true,
                delegate: _HeaderDelegate(
                  columns: columns,
                  sort: _sort,
                  descending: _descending,
                  onSort: _sortBy,
                  colors: DesktopColors.of(context),
                ),
              ),
            if (reorderable)
              SliverReorderableList(
                itemCount: rows.length,
                itemExtent: rowHeight,
                itemBuilder: row,
                onReorder: (from, to) {
                  if (to > from) to--;
                  context
                      .read<LibraryProvider>()
                      .movePlaylistTrack(widget.playlistId!, from, to);
                },
              )
            else
              SliverFixedExtentList.builder(
                itemCount: rows.length,
                itemExtent: rowHeight,
                itemBuilder: row,
              ),
          ]);
        },
      );
}

class _Columns {
  const _Columns({required this.album, required this.added});
  final bool album;
  final bool added;

  @override
  bool operator ==(Object other) =>
      other is _Columns && other.album == album && other.added == added;

  @override
  int get hashCode => Object.hash(album, added);

  /// The same widths for the header and every row.
  Widget lay({
    required Widget number,
    required Widget title,
    required Widget album,
    required Widget added,
    required Widget actions,
    Widget copy = const SizedBox.shrink(),
    required Widget duration,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          SizedBox(width: 36, child: Center(child: number)),
          const SizedBox(width: 12),
          Expanded(flex: 6, child: title),
          if (this.album) ...[
            const SizedBox(width: 16),
            Expanded(flex: 4, child: album),
          ],
          if (this.added) ...[
            const SizedBox(width: 16),
            Expanded(flex: 2, child: added),
          ],
          const SizedBox(width: 8),
          SizedBox(width: 36, child: copy),
          SizedBox(width: 36, child: actions),
          SizedBox(
            width: 60,
            child: Align(alignment: Alignment.centerRight, child: duration),
          ),
          const SizedBox(width: 36),
        ]),
      );
}

class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  const _HeaderDelegate({
    required this.columns,
    required this.sort,
    required this.descending,
    required this.onSort,
    required this.colors,
  });
  final _Columns columns;
  final _Column? sort;
  final bool descending;
  final ValueChanged<_Column> onSort;
  final DesktopColors colors;

  @override
  double get minExtent => 40;
  @override
  double get maxExtent => 40;

  @override
  bool shouldRebuild(_HeaderDelegate oldDelegate) =>
      oldDelegate.columns != columns ||
      oldDelegate.sort != sort ||
      oldDelegate.descending != descending ||
      oldDelegate.colors != colors;

  Widget _label(_Column column, String text, {IconData? icon}) {
    final active = sort == column;
    final color = active ? colors.text : colors.muted;
    return Align(
      alignment: icon == null ? Alignment.centerLeft : Alignment.centerRight,
      child: InkWell(
        onTap: () => onSort(column),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon == null)
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: color),
                ),
              )
            else
              Tooltip(message: text, child: Icon(icon, size: 16, color: color)),
            if (active)
              Icon(
                descending
                    ? Icons.arrow_drop_down_rounded
                    : Icons.arrow_drop_up_rounded,
                size: 18,
                color: colors.accent,
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final l10n = context.l10n;
    return Material(
      // Opaque only once rows scroll under it: at rest the page's tint
      // shows through.
      color: overlapsContent || shrinkOffset > 0
          ? colors.panel
          : colors.panel.withValues(alpha: 0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.hover)),
        ),
        child: columns.lay(
          number: Text('#', style: TextStyle(color: colors.muted)),
          title: _label(_Column.title, l10n.columnTitle),
          album: _label(_Column.album, l10n.columnAlbum),
          added: _label(_Column.added, l10n.columnAdded),
          actions: const SizedBox.shrink(),
          duration: _label(_Column.duration, l10n.columnDuration,
              icon: Icons.schedule_rounded),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.track,
    required this.index,
    required this.columns,
    required this.albumNumbers,
    required this.reorderable,
    required this.selected,
    required this.targets,
    required this.onClick,
    required this.onPlay,
    required this.onMenu,
  });

  final MusicTrack track;
  final int index;
  final _Columns columns;
  final bool albumNumbers;
  final bool reorderable;
  final bool selected;
  final List<MusicTrack> Function() targets;
  final VoidCallback onClick;
  final VoidCallback onPlay;
  final ValueChanged<Offset> onMenu;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final l10n = context.l10n;
    final state = trackPlayback(context, track);
    final muted = TextStyle(fontSize: 13, color: colors.muted);
    final navigator = context.read<DesktopNavigator>();
    void prepare() => context.read<PlayerProvider>().prepare([track]);
    final row = Hoverable(
        onLinger: prepare,
        builder: (context, hovered) {
          final Widget number;
          if (hovered) {
            number = IconButton(
              tooltip: state.playing ? l10n.actionPause : l10n.actionPlay,
              padding: EdgeInsets.zero,
              iconSize: 22,
              color: colors.text,
              onPressed: state.current
                  ? context.read<PlayerProvider>().toggle
                  : onPlay,
              icon: Icon(state.playing
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded),
            );
          } else if (state.loading) {
            number = SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.accent,
              ),
            );
          } else if (state.playing) {
            number =
                Icon(Icons.graphic_eq_rounded, size: 18, color: colors.accent);
          } else {
            number = Text(
              '${albumNumbers ? track.trackNumber ?? index + 1 : index + 1}',
              style: TextStyle(
                fontSize: 14,
                color: state.current ? colors.accent : colors.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            );
          }
          return Material(
            color: selected
                ? colors.selected
                : hovered
                    ? colors.hover
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            child: columns.lay(
              number: number,
              title: Row(children: [
                if (!albumNumbers) ...[
                  TrackArtwork(
                    track: track,
                    size: 40,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: state.current ? colors.accent : colors.text,
                        ),
                      ),
                      LinkText(
                        l10n.metadata(track.artist),
                        style: muted,
                        onTap: track.isAudiobook
                            ? null
                            : () => navigator.go(
                                DesktopPage(DesktopView.artist, track.artist)),
                      ),
                    ],
                  ),
                ),
              ]),
              album: Align(
                alignment: Alignment.centerLeft,
                child: LinkText(
                  l10n.metadata(track.album),
                  style: muted,
                  onTap: track.isAudiobook
                      ? null
                      : () => navigator
                          .go(DesktopPage(DesktopView.album, track.album)),
                ),
              ),
              added: Text(
                DateFormat.yMMMd(Localizations.localeOf(context).toString())
                    .format(track.addedAt.toLocal()),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
              actions: track.favorite || hovered
                  ? IconButton(
                      tooltip: track.favorite
                          ? l10n.removeFavorite
                          : l10n.addFavorite,
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      color: track.favorite ? colors.accent : colors.muted,
                      onPressed: () => context
                          .read<LibraryProvider>()
                          .toggleFavorite(track.id),
                      icon: Icon(track.favorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded),
                    )
                  : const SizedBox.shrink(),
              copy: _CopyState(track: track, hovered: hovered),
              duration: Text(
                track.durationMs == null
                    ? ''
                    : formatTime(Duration(milliseconds: track.durationMs!)),
                style: muted.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          );
        });
    final interactive = Semantics(
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onClick,
        onSecondaryTapUp: (details) => onMenu(details.globalPosition),
        child: row,
      ),
    );
    return Stack(children: [
      Positioned.fill(
        child: Draggable<List<MusicTrack>>(
          data: targets(),
          dragAnchorStrategy: pointerDragAnchorStrategy,
          maxSimultaneousDrags: 1,
          feedback: _DragLabel(track: track, count: targets().length),
          child: interactive,
        ),
      ),
      Positioned(
        right: 8,
        top: 0,
        bottom: 0,
        child: reorderable
            ? ReorderableDragStartListener(
                index: index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Tooltip(
                    message: l10n.reorder,
                    child: SizedBox(
                      width: 32,
                      child: Icon(Icons.drag_handle_rounded,
                          size: 18, color: colors.muted),
                    ),
                  ),
                ),
              )
            : Builder(
                builder: (context) => Center(
                  child: IconButton(
                    tooltip: l10n.trackOptions,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 32, height: 32),
                    iconSize: 18,
                    color: colors.muted,
                    onPressed: () {
                      final box = context.findRenderObject()! as RenderBox;
                      onMenu(
                          box.localToGlobal(box.size.bottomLeft(Offset.zero)));
                    },
                    icon: const Icon(Icons.more_horiz_rounded),
                  ),
                ),
              ),
      ),
    ]);
  }
}

class _DragLabel extends StatelessWidget {
  const _DragLabel({required this.track, required this.count});
  final MusicTrack track;
  final int count;

  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: const Offset(12, 8),
        child: Material(
          color: const Color(0xFF6A3DF0),
          borderRadius: BorderRadius.circular(4),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 260),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              count == 1 ? track.title : context.l10n.trackCount(count),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ),
      );
}

/// Whether a track has a copy here: a mark when it has, its progress on the
/// way, and otherwise a button to ask for one under the pointer.
class _CopyState extends StatelessWidget {
  const _CopyState({required this.track, required this.hovered});
  final MusicTrack track;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final l10n = context.l10n;
    if (!track.isStream) {
      if (!track.isReleasable) return const SizedBox.shrink();
      return Tooltip(
        message: l10n.onThisComputer,
        child: Icon(Icons.download_done_rounded, size: 18, color: colors.muted),
      );
    }
    final progress = context.select<DownloadQueueProvider, double?>(
        (downloads) => downloads.activeProgress(track.uri));
    if (progress != null) {
      return Center(
        child: SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            value: progress < 0 ? 0 : progress,
            color: colors.accent,
            backgroundColor: colors.selected,
          ),
        ),
      );
    }
    if (!hovered) return const SizedBox.shrink();
    return IconButton(
      tooltip: l10n.keepOnComputer,
      padding: EdgeInsets.zero,
      iconSize: 18,
      color: colors.muted,
      onPressed: () => downloadTracks(context, [track]),
      icon: const Icon(Icons.download_rounded),
    );
  }
}

/// Queues a copy of the streamed ones among [tracks].
Future<void> downloadTracks(
  BuildContext context,
  List<MusicTrack> tracks,
) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final servers = context.read<ServerProvider>();
  final downloads = context.read<DownloadQueueProvider>();
  // Tracks may come from several servers, each with its own access.
  final batches =
      <String, ({Map<String, String> headers, List<RemoteAudioEntry> files})>{};
  for (final track in tracks.where((track) => track.isStream)) {
    final headers = servers.headersFor(Uri.parse(track.uri));
    batches
        .putIfAbsent(
            headers['Authorization'] ?? '', () => (headers: headers, files: []))
        .files
        .add(remoteEntryOf(track));
  }
  try {
    var queued = 0;
    for (final batch in batches.values) {
      queued += await downloads.enqueueAll(batch.files, headers: batch.headers);
    }
    messenger.showSnackBar(SnackBar(
      content: Text(queued == 0
          ? l10n.nothingNewToDownload
          : l10n.downloadingTracks(queued)),
    ));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.downloadFailed)));
  }
}

/// Everything that can be done with [tracks], at the pointer.
Future<void> showTrackMenu(
  BuildContext context, {
  required Offset position,
  required List<MusicTrack> tracks,
  String? playlistId,
}) async {
  if (tracks.isEmpty) return;
  final l10n = context.l10n;
  final navigator = context.read<DesktopNavigator>();
  final player = context.read<PlayerProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final single = tracks.length == 1 ? tracks.single : null;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  PopupMenuItem<String> item(String value, IconData icon, String label) =>
      PopupMenuItem(
        value: value,
        height: 40,
        child: Row(children: [
          Icon(icon, size: 18, color: DesktopColors.of(context).muted),
          const SizedBox(width: 12),
          Flexible(child: Text(label, style: const TextStyle(fontSize: 14))),
        ]),
      );
  final action = await showMenu<String>(
    context: context,
    position: RelativeRect.fromRect(
      overlay.globalToLocal(position) & Size.zero,
      Offset.zero & overlay.size,
    ),
    items: [
      if (single == null)
        PopupMenuItem(
          enabled: false,
          height: 32,
          child: Text(l10n.selectedCount(tracks.length),
              style: const TextStyle(fontSize: 12)),
        ),
      item('next', Icons.playlist_play_rounded, l10n.playNext),
      item('queue', Icons.queue_music_rounded, l10n.addToQueue),
      item('add', Icons.playlist_add_rounded, l10n.addToPlaylist),
      if (playlistId != null)
        item('remove', Icons.playlist_remove_rounded, l10n.removeFromPlaylist),
      if (single != null && !single.isAudiobook) ...[
        const PopupMenuDivider(),
        if (single.album != MusicTrack.unknownAlbum)
          item('album', Icons.album_rounded, l10n.goToAlbum),
        if (single.artist != MusicTrack.unknownArtist)
          item('artist', Icons.person_rounded, l10n.goToArtist),
      ],
      if (tracks.any((track) => track.isStream || track.isReleasable))
        const PopupMenuDivider(),
      if (tracks.any((track) => track.isStream))
        item('download', Icons.download_rounded, l10n.keepOnComputer),
      if (tracks.any((track) => track.isReleasable))
        item('release', Icons.cloud_outlined, l10n.removeFromComputer),
      // Files the app only lists are never deleted, and those of a server
      // would come back.
      if (tracks.every((track) =>
          track.source != MusicSource.deviceMedia &&
          !track.isStream &&
          !track.isReleasable)) ...[
        const PopupMenuDivider(),
        item('delete', Icons.delete_outline_rounded, l10n.deleteFromLibrary),
      ],
    ],
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'next':
      await player.playNextAll(tracks);
      messenger.showSnackBar(SnackBar(content: Text(l10n.playingNext)));
    case 'queue':
      await player.addAllToQueue(tracks);
      messenger.showSnackBar(
          SnackBar(content: Text(l10n.addedToQueue(tracks.length))));
    case 'add':
      await showAddToPlaylistSheet(context, tracks);
    case 'remove':
      if (single != null) {
        await removeFromPlaylist(context, playlistId!, single);
      } else {
        final library = context.read<LibraryProvider>();
        for (final track in tracks) {
          await library.removeTrackFromPlaylist(playlistId!, track.id);
        }
      }
    case 'album':
      navigator.go(DesktopPage(DesktopView.album, single!.album));
    case 'artist':
      navigator.go(DesktopPage(DesktopView.artist, single!.artist));
    case 'download':
      await downloadTracks(context, tracks);
    case 'release':
      try {
        final count = await context
            .read<LibraryProvider>()
            .releaseDownloads([for (final track in tracks) track.id]);
        messenger.showSnackBar(
            SnackBar(content: Text(l10n.removedFromComputer(count))));
      } on FileSystemException {
        // Windows keeps the file being played locked.
        messenger.showSnackBar(SnackBar(content: Text(l10n.deleteFailed)));
      }
    case 'delete':
      await confirmDeleteTracks(context, tracks);
  }
}
