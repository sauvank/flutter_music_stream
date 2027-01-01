import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/l10n/l10n.dart';
import 'package:music_reader_app/models/book_guide.dart';
import 'package:music_reader_app/models/book_text.dart';
import 'package:music_reader_app/models/music_track.dart';
import 'package:music_reader_app/providers/book_guide_provider.dart';
import 'package:music_reader_app/providers/bookmark_provider.dart';
import 'package:music_reader_app/providers/library_provider.dart';
import 'package:music_reader_app/providers/player_provider.dart';
import 'package:music_reader_app/services/library_service.dart';
import 'package:music_reader_app/services/playlist_service.dart';
import 'package:music_reader_app/widgets/book_bookmarks.dart';
import 'package:music_reader_app/widgets/book_characters.dart';
import 'package:music_reader_app/widgets/book_guide_panel.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_audio_player.dart';

void main() {
  Map<String, Object?> note(String name, int fromMs,
          [Map<String, Object?> more = const {}]) =>
      {
        'name': name,
        'states': [
          {'fromMs': fromMs, 'text': 'About $name'},
        ],
        ...more,
      };
  final guide = BookGuide.parse(jsonEncode({
    'version': 1,
    'characters': [
      for (final (id, ms) in [('Ana', 0), ('Bob', 0), ('Zed', 90000)])
        {
          'id': id,
          'states': [
            {'fromMs': ms, 'name': id, 'text': 'About $id'},
          ],
        },
    ],
    'scenes': [
      {
        'fromMs': 1000,
        'image': 'a.jpg',
        'who': ['Bob', 'Zed', 'Nobody'],
      },
    ],
    'words': [note('Spice', 1000), note('Worm', 90000), note('Amtal', 2000)],
    'map': {
      'image': 'map.jpg',
      'ratio': 1,
      'places': [
        note('Town', 1000, {'x': .5, 'y': .5}),
        note('Cave', 90000, {'x': .9, 'y': .1}),
      ],
    },
    'text': 'text.json',
  }));
  final text = BookText([
    for (var i = 0; i < 100; i++) (fromMs: i * 10000, text: 'Line $i.'),
  ]);

  late FakeAudioPlayer audio;
  late PlayerProvider player;

  Future<void> show(WidgetTester tester, Widget child) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = const Size(340, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    audio = FakeAudioPlayer();
    player = PlayerProvider(audioPlayer: audio, fadeDuration: Duration.zero);
    addTearDown(player.dispose);
    final track = MusicTrack(
        id: 'b', title: 'b', uri: 'file:///b.m4b', addedAt: DateTime.utc(2026));
    await player.playTrack(track, [track]);
    audio.emitPosition(const Duration(seconds: 30));
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider(
            create: (_) =>
                LibraryProvider(LibraryService(), PlaylistService())),
        ChangeNotifierProvider(create: (_) => BookmarkProvider()),
        ChangeNotifierProvider<BookGuideProvider>(
            create: (_) => _Guide(guide, text)),
      ],
      child: MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('words and places wait for their moment', (tester) async {
    await show(tester, const BookGuidePanel());
    await tester.tap(find.text('Lexique'));
    await tester.pumpAndSettle();
    expect(find.text('Spice'), findsOneWidget);
    expect(find.text('Worm'), findsNothing);
    expect(tester.getTopLeft(find.text('Amtal')).dy,
        lessThan(tester.getTopLeft(find.text('Spice')).dy));
    await tester.enterText(find.byType(TextField), 'spi');
    await tester.pumpAndSettle();
    expect(find.text('Amtal'), findsNothing);

    await tester.tap(find.text('Carte'));
    await tester.pumpAndSettle();
    expect(find.text('About Town'), findsOneWidget);
    expect(find.text('Cave'), findsNothing);
    await tester.tap(find.text('Plein écran'));
    await tester.pumpAndSettle();
    expect(find.text('About Town'), findsOneWidget);
  });

  testWidgets('the text follows the voice and gives little away',
      (tester) async {
    await show(tester, const BookGuidePanel());
    await tester.tap(find.text('Texte'));
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(find.text('Line 3.')).dy;
    expect(find.text('Line 7.'), findsOneWidget);
    expect(find.text('Line 8.'), findsNothing);

    audio.emitPosition(const Duration(seconds: 41));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Line 4.')).dy, closeTo(top, 1));
    expect(find.text('Line 8.'), findsOneWidget);

    // A jump lands on its line.
    audio.emitPosition(const Duration(seconds: 505));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Line 50.')).dy, closeTo(top, 1));

    // Reading back stays put while the voice goes on.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 60));
    await tester.pumpAndSettle();
    final moved = tester.getTopLeft(find.text('Line 49.')).dy;
    audio.emitPosition(const Duration(seconds: 511));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Line 49.')).dy, closeTo(moved, 1));
    await tester.tap(find.text('Suivre la voix'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Line 51.')).dy, closeTo(top, 1));

    await tester.tap(find.text('Line 50.'));
    await tester.pumpAndSettle();
    expect(audio.currentPosition, const Duration(seconds: 500));
  });

  testWidgets('shows who is in the scene, known characters only',
      (tester) async {
    await show(
      tester,
      Builder(
          builder: (context) =>
              BookSceneFaces(track: context.watch<PlayerProvider>().current!)),
    );
    expect(find.text('Ana'), findsNothing);
    expect(find.text('Zed'), findsNothing);
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    expect(find.text('About Bob'), findsOneWidget);
  });

  testWidgets('bookmarks a moment with a note, and goes back to it',
      (tester) async {
    await show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showBookBookmarksSheet(context, player.current!),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marquer cet instant'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Superbe');
    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('0:30'), findsOneWidget);

    audio.emitPosition(const Duration(seconds: 80));
    await tester.tap(find.text('Superbe'));
    await tester.pumpAndSettle();
    expect(audio.currentPosition, const Duration(seconds: 30));
  });
}

class _Guide extends BookGuideProvider {
  _Guide(this._guide, this._text) : super(headersFor: (_) => const {});
  final BookGuide _guide;
  final BookText _text;

  @override
  BookGuide? guideOf(MusicTrack? track) => _guide;

  @override
  Future<BookText> text(MusicTrack track, String file) async => _text;
}
