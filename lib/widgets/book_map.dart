import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/book_guide.dart';
import '../models/music_track.dart';
import 'book_scene.dart';

typedef KnownPlace = ({GuidePlace note, GuideRecap state});

/// The map of the book with the places met so far, and what is known of them.
class BookMapView extends StatefulWidget {
  const BookMapView({
    super.key,
    required this.track,
    required this.map,
    required this.places,
    this.full = false,
  });
  final MusicTrack track;
  final GuideMap map;
  final List<KnownPlace> places;

  /// Shown on a page of its own.
  final bool full;

  @override
  State<BookMapView> createState() => _BookMapViewState();
}

class _BookMapViewState extends State<BookMapView> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final selected = widget.places
            .where((place) => place.note.name == _selected)
            .firstOrNull ??
        widget.places.firstOrNull;
    final map = Center(
      heightFactor: widget.full ? null : 1,
      child: AspectRatio(
        aspectRatio: widget.map.ratio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: InteractiveViewer(
            maxScale: 5,
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                fit: StackFit.expand,
                children: [
                  BookSceneImage(
                    track: widget.track,
                    image: widget.map.image,
                    placeholder: ColoredBox(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                    ),
                  ),
                  for (final place in widget.places)
                    _pin(place, box.biggest, place == selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.full) {
      return Column(children: [
        Expanded(child: map),
        if (selected != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640, maxHeight: 200),
            child: SingleChildScrollView(child: _tile(selected, true)),
          ),
      ]);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: map,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _open(context),
            icon: const Icon(Icons.fullscreen_rounded),
            label: Text(context.l10n.guideMapFull),
          ),
        ),
        for (final place in widget.places) _tile(place, place == selected),
      ],
    );
  }

  Future<void> _open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(context.l10n.guideMap)),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: BookMapView(
                track: widget.track,
                map: widget.map,
                places: widget.places,
                full: true,
              ),
            ),
          ),
        ),
      ));

  Widget _pin(KnownPlace place, Size size, bool selected) {
    const width = 110.0;
    final right = place.note.x > .75;
    final left = place.note.x < .25;
    final align = left
        ? CrossAxisAlignment.start
        : right
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.center;
    final x = place.note.x * size.width;
    return Positioned(
      // The dot stays on its place, the name turns inwards near an edge.
      left: left
          ? x - 8
          : right
              ? x - width + 8
              : x - width / 2,
      top: place.note.y * size.height - 8,
      width: width,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selected = place.note.name),
        child: Column(
          crossAxisAlignment: align,
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : const Color(0xFF7A2E12),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
            // Names would overlap on the small map.
            if (selected || widget.full)
              Text(
                place.note.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: left
                    ? TextAlign.start
                    : right
                        ? TextAlign.end
                        : TextAlign.center,
                style: TextStyle(
                  fontSize: selected ? 12 : 11,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF2B1608),
                  shadows: const [
                    Shadow(color: Color(0xFFFFF1D6), blurRadius: 3),
                    Shadow(color: Color(0xFFFFF1D6), blurRadius: 6),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(KnownPlace place, bool selected) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        selected: selected,
        selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
        selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
        title: Text(place.note.name,
            style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(place.state.text),
        onTap: () => setState(() => _selected = place.note.name),
      );
}
