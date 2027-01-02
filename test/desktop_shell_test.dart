import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/models/book_guide.dart';
import 'package:music_reader_app/models/music_playlist.dart';
import 'package:music_reader_app/models/music_track.dart';
import 'package:music_reader_app/screens/desktop/desktop_navigation.dart';
import 'package:music_reader_app/screens/desktop/desktop_track_table.dart';
import 'package:music_reader_app/screens/desktop/desktop_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/desktop_harness.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<DesktopHarness> harness() =>
      DesktopHarness.create(tracks: _tracks, playlists: [_playlist]);

  Finder row(String title) => find.descendant(
        of: find.byType(DesktopTrackTable),
        matching: find.text(title),
      );

  List<String> visibleOrder(WidgetTester tester, List<String> titles) => titles
      .toList()
    ..sort((a, b) =>
        tester.getTopLeft(row(a)).dy.compareTo(tester.getTopLeft(row(b)).dy));

  testWidgets('an album opens from home and back returns to it',
      (tester) async {
    final app = await harness();
    await app.show(tester);
    await tester.tap(find.text('Aurore').first);
    await settle(tester);
    expect(app.navigator.page, const DesktopPage(DesktopView.album, 'Aurore'));
    expect(visibleOrder(tester, ['Zénith', 'Brume']), ['Zénith', 'Brume']);

    await tester.tap(find.byTooltip('Page précédente'));
    await settle(tester);
    expect(app.navigator.page, const DesktopPage(DesktopView.home));
  });

  testWidgets('one click selects and a double click plays the shown order',
      (tester) async {
    final app = await harness();
    app.navigator.go(const DesktopPage(DesktopView.tracks));
    await app.show(tester);

    await tester.tap(row('Brume'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(app.player.current, isNull);
    await tester.tap(row('Brume'));
    await settle(tester);
    expect(app.player.current?.title, 'Brume');
    expect(app.player.queue.map((track) => track.title),
        ['Brume', 'Écho', 'Zénith']);
  });

  testWidgets('a playlist sharing the current track can still be started',
      (tester) async {
    final app = await harness();
    app.navigator.go(const DesktopPage(DesktopView.playlist, 'p'));
    await app.player.playTrack(_tracks.first, [_tracks.first]);
    await app.show(tester);
    await tester.tap(find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.widgetWithIcon(PlayCircle, Icons.play_arrow_rounded),
    ));
    await settle(tester);
    expect(app.player.queue.map((track) => track.id), ['z', 'b', 'e']);
    expect(app.player.playing, isTrue);
  });

  testWidgets('columns sort both ways, then restore the original order',
      (tester) async {
    final app = await harness();
    app.navigator.go(const DesktopPage(DesktopView.playlist, 'p'));
    await app.show(tester);
    const titles = ['Zénith', 'Brume', 'Écho'];
    expect(visibleOrder(tester, titles), ['Zénith', 'Brume', 'Écho']);
    for (final expected in [
      ['Brume', 'Écho', 'Zénith'],
      ['Zénith', 'Écho', 'Brume'],
      ['Zénith', 'Brume', 'Écho'],
    ]) {
      await tester.tap(find.text('Titre'));
      await settle(tester);
      expect(visibleOrder(tester, titles), expected);
    }
  });

  testWidgets('Ctrl adds to the selection and the menu acts on all of it',
      (tester) async {
    final app = await harness();
    app.navigator.go(const DesktopPage(DesktopView.playlist, 'p'));
    await app.show(tester);
    await tester.tap(row('Zénith'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(row('Écho'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    await tester.tap(row('Écho'), buttons: kSecondaryMouseButton);
    await settle(tester);
    expect(find.text('2 sélectionnés'), findsOneWidget);
    await tester.tap(find.text('Retirer de la playlist'));
    await settle(tester);
    expect(app.library.playlists.single.trackIds, ['b']);
  });

  testWidgets('a track dropped on a playlist joins it', (tester) async {
    final app = await DesktopHarness.create(
      tracks: _tracks,
      playlists: [
        _playlist.copyWith(trackIds: ['z']),
      ],
    );
    app.navigator.go(const DesktopPage(DesktopView.tracks));
    await app.show(tester);
    final drag = await tester.startGesture(
      tester.getCenter(row('Brume')),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(-30, 0));
    await tester.pump();
    await drag.moveTo(tester.getCenter(find.text('Route').first));
    await tester.pump();
    await drag.up();
    await settle(tester);
    expect(app.library.playlists.single.trackIds, ['z', 'b']);
  });

  testWidgets('search ignores accents and leads to the artist', (tester) async {
    final app = await harness();
    await app.show(tester);
    await tester.enterText(find.byType(TextField), 'echo');
    await settle(tester);
    expect(app.navigator.page.view, DesktopView.search);
    expect(row('Écho'), findsOneWidget);
    expect(row('Brume'), findsNothing);
    await tester.tap(find.descendant(
        of: find.byType(DesktopTrackTable), matching: find.text('Nadir')));
    await settle(tester);
    expect(app.navigator.page, const DesktopPage(DesktopView.artist, 'Nadir'));
  });

  testWidgets('space plays or pauses, except while typing', (tester) async {
    final app = await harness();
    await app.player.playTrack(_tracks.first, _tracks);
    await app.show(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(app.player.playing, isFalse);

    await tester.tap(find.byType(TextField));
    await settle(tester);
    // Unhandled, so the text field receives the character.
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.space), isFalse);
    expect(app.player.playing, isFalse);

    // Leaving the field gives the shortcuts back.
    await tester.tapAt(const Offset(720, 880));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(app.player.playing, isTrue);
  });

  testWidgets('space also works above the pages and on a focused button',
      (tester) async {
    final app = await harness();
    await app.player.playTrack(_tracks.first, _tracks);
    await app.show(tester);
    var pressed = 0;
    final dialog = showDialog<void>(
      context: tester.element(find.byType(Scaffold).first),
      builder: (_) => AlertDialog(
        content: const TextField(key: Key('note')),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => pressed++,
            child: const Text('Bouton'),
          ),
        ],
      ),
    );
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(app.player.playing, isFalse);
    expect(pressed, 0);

    await tester.tap(find.byKey(const Key('note')));
    await settle(tester);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.space), isFalse);
    expect(app.player.playing, isFalse);

    // Held down, it counts once.
    Navigator.of(tester.element(find.byKey(const Key('note')))).pop();
    await dialog;
    await settle(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(app.player.playing, isTrue);
  });

  testWidgets('Ctrl+K searches and Alt+Left goes back', (tester) async {
    final app = await harness();
    app.navigator.go(const DesktopPage(DesktopView.albums));
    await app.show(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await settle(tester);
    expect(app.navigator.page.view, DesktopView.home);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(app.navigator.page.view, DesktopView.search);
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus,
        isTrue);
  });

  testWidgets('deleting a playlist leaves its page', (tester) async {
    final app = await harness();
    app.navigator.go(const DesktopPage(DesktopView.playlist, 'p'));
    await app.show(tester);
    await tester.tap(find.byTooltip('Supprimer'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await settle(tester);
    expect(app.library.playlists, isEmpty);
    expect(app.navigator.page.view, DesktopView.home);
  });

  testWidgets('the bar of an audiobook spans its current chapter',
      (tester) async {
    final app = await harness();
    final book = _tracks.last;
    await app.player.playTrack(book, [book]);
    await app.show(tester);
    final bar = find.byKey(const ValueKey('book#0'));
    expect(bar, findsOneWidget);
    expect(find.byTooltip('Chapitre 1/2\n0:00 / 3:21'), findsNWidgets(2));
    await tester.tapAt(tester.getCenter(bar));
    await settle(tester);
    // Half of the first minute, not half of the book.
    expect(app.player.position.inSeconds, closeTo(30, 1));

    app.audio.emitPosition(const Duration(seconds: 70));
    await settle(tester);
    expect(find.byTooltip('Chapitre 2/2\n1:10 / 3:21'), findsNWidgets(2));
    expect(find.text('0:10'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('book#1'))));
    await settle(tester);
    // Halfway between 1:00 and 3:21.
    expect(app.player.position.inSeconds, closeTo(130, 2));
  });

  testWidgets('the guide of a book stops where it is heard', (tester) async {
    final app = await DesktopHarness.create(tracks: _tracks, guide: _guide);
    final book = _tracks.last;
    await app.player.playTrack(book, [book]);
    await app.show(tester);
    await tester.tap(find.byTooltip('Résumé et personnages'));
    await settle(tester);
    expect(find.text('Rien à raconter pour l’instant : continuez l’écoute.'),
        findsOneWidget);

    app.audio.emitPosition(const Duration(seconds: 70));
    await settle(tester);
    expect(find.text('Le prologue.'), findsOneWidget);
    expect(find.text('La fin.'), findsNothing);
    await tester.tap(find.text('Personnages'));
    await settle(tester);
    expect(find.text('L’inconnu'), findsOneWidget);
    expect(find.text('Le roi'), findsNothing);

    app.audio.emitPosition(const Duration(seconds: 130));
    await settle(tester);
    expect(find.text('L’inconnu'), findsNothing);
    expect(find.text('Le roi'), findsOneWidget);
  });

  testWidgets('volume is muted and restored', (tester) async {
    final app = await harness();
    await app.player.setVolume(.6);
    await app.show(tester);
    await tester.tap(find.byTooltip('Couper le son'));
    await settle(tester);
    expect(app.player.volume, 0);
    await tester.tap(find.byTooltip('Rétablir le son'));
    await settle(tester);
    expect(app.player.volume, closeTo(.6, .001));
  });

  // Every page, at each layout step, with and without large text.
  for (final (size, scale) in [
    (const Size(840, 600), 1.0),
    (const Size(1010, 700), 1.0),
    (const Size(1280, 720), 1.5),
    (const Size(1920, 1080), 1.0),
  ]) {
    testWidgets('pages fit ${size.width.round()} px at text ×$scale',
        (tester) async {
      final app = await harness();
      await app.player.playTrack(_tracks.first, _tracks);
      await app.show(tester, size: size, textScale: scale);
      for (final page in [
        const DesktopPage(DesktopView.home),
        const DesktopPage(DesktopView.search),
        const DesktopPage(DesktopView.tracks),
        const DesktopPage(DesktopView.favorites),
        const DesktopPage(DesktopView.history),
        const DesktopPage(DesktopView.albums),
        const DesktopPage(DesktopView.artists),
        const DesktopPage(DesktopView.genres),
        const DesktopPage(DesktopView.playlists),
        const DesktopPage(DesktopView.audiobooks),
        const DesktopPage(DesktopView.album, 'Aurore'),
        const DesktopPage(DesktopView.artist, 'Nadir'),
        const DesktopPage(DesktopView.playlist, 'p'),
        const DesktopPage(DesktopView.audiobook, 'Le Livre\u0000Autrice'),
        const DesktopPage(DesktopView.playlist, 'gone'),
        const DesktopPage(DesktopView.servers),
      ]) {
        app.navigator.go(page);
        await settle(tester);
        expect(tester.takeException(), isNull,
            reason: '${page.view.name} ${page.id}');
      }
      for (final panel in [DesktopPanel.nowPlaying, DesktopPanel.queue]) {
        app.navigator.showPanel(panel);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: panel.name);
      }
      final book = _tracks.last;
      await app.player.playTrack(book, [book]);
      app.navigator.showPanel(DesktopPanel.nowPlaying);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: 'audiobook');
    });
  }

  test('forgetting a page merges the neighbours it separated', () {
    const home = DesktopPage(DesktopView.home);
    const list = DesktopPage(DesktopView.playlist, 'p');
    final navigator = DesktopNavigator()
      ..go(list)
      ..go(home)
      ..go(list)
      ..forget(list);
    expect(navigator.page, home);
    expect(navigator.canGoBack, isFalse);
    expect(navigator.canGoForward, isFalse);
  });
}

MusicTrack _track(
  String id,
  String title,
  String artist,
  String album,
  int number, {
  String extension = 'mp3',
  List<TrackChapter> chapters = const [],
}) =>
    MusicTrack(
      id: id,
      title: title,
      artist: artist,
      album: album,
      trackNumber: number,
      durationMs: 200000 + number * 1000,
      uri: 'file:///music/$id.$extension',
      addedAt: DateTime.utc(2026, 1, number),
      lastPlayedAt: DateTime.utc(2026, 2, number),
      favorite: number == 1,
      metadataRead: true,
      chapters: chapters,
    );

final _tracks = [
  _track('z', 'Zénith', 'Lune', 'Aurore', 1),
  _track('b', 'Brume', 'Lune', 'Aurore', 2),
  _track('e', 'Écho', 'Nadir', 'Vallée', 3),
  _track('book', 'Le Livre', 'Autrice', 'Le Livre', 1,
      extension: 'm4b',
      chapters: const [
        TrackChapter(startMs: 0, title: 'Prologue'),
        TrackChapter(startMs: 60000, title: 'Chapitre 1'),
      ]),
];

const _guide = BookGuide(
  recaps: [
    GuideRecap(fromMs: 60000, chapter: 1, text: 'Le prologue.'),
    GuideRecap(fromMs: 200000, chapter: 2, text: 'La fin.'),
  ],
  characters: [
    GuideCharacter(id: 'roi', states: [
      GuideCharacterState(fromMs: 30000, name: 'L’inconnu', text: 'Il marche.'),
      GuideCharacterState(fromMs: 120000, name: 'Le roi', text: 'Il règne.'),
    ]),
  ],
);

final _playlist = MusicPlaylist(
  id: 'p',
  name: 'Route',
  description: 'Pour les longs trajets',
  trackIds: const ['z', 'b', 'e'],
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);
