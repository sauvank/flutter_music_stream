import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:music_reader_app/widgets/book_slideshow.dart';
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
          'names': {id: 0, if (id == 'Bob') 'Bob Lee': 0},
          'states': [
            {'fromMs': ms, 'name': id, 'text': 'About $id'},
            if (id == 'Bob')
              {'fromMs': 700000, 'name': id, 'text': 'Gone', 'dead': true},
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
    'voices': [
      [40000, 42000, 'Bob'],
      [42000, 44000, 'Ana'],
    ],
    'casts': [
      [
        500000,
        ['Ana', 'Zed']
      ],
      [510000, []],
      [520000, null],
    ],
  }));
  final text = BookText([
    for (var i = 0; i < 100; i++)
      (
        fromMs: i * 10000,
        text: i == 60 ? 'Said « Bob Lee » to Zed and Bobby.' : 'Line $i.',
        wordsMs: i == 60
            ? [
                for (final s in [0, 2, 2, 3, 3, 4, 5, 6, 7]) 600000 + s * 1000
              ]
            : const [],
      ),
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
        id: 'b',
        title: 'b',
        uri: 'file:///b.m4b',
        durationMs: 1000000,
        addedAt: DateTime.utc(2026));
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

  testWidgets('words light up with the voice, and names open their card',
      (tester) async {
    await show(tester, const BookGuidePanel());
    await tester.tap(find.text('Texte'));
    await tester.pumpAndSettle();

    final line = find.textContaining('Said');
    String? lit() {
      String? found;
      tester
          .widget<RichText>(
              find.descendant(of: line, matching: find.byType(RichText)))
          .text
          .visitChildren((span) {
        if (span.style?.backgroundColor != null) {
          found = '${found ?? ''}${(span as TextSpan).text}';
        }
        return true;
      });
      return found;
    }

    audio.emitPosition(const Duration(milliseconds: 600500));
    await tester.pumpAndSettle();
    expect(lit(), 'Said');
    final size = tester.getSize(line);
    audio.emitPosition(const Duration(milliseconds: 602000));
    await tester.pumpAndSettle();
    expect(lit(), '« Bob', reason: 'the quotation mark goes with its word');
    audio.emitPosition(const Duration(milliseconds: 603000));
    await tester.pumpAndSettle();
    expect(lit(), 'Lee »');
    expect(tester.getSize(line), size);

    await tester.tapOnText(find.textRange.ofSubstring('Bob').first);
    await tester.pumpAndSettle();
    expect(find.text('About Bob'), findsOneWidget);
  });

  testWidgets('the slideshow shows what is chosen, and keeps the controls',
      (tester) async {
    final display = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.sauvank.musicstream/display'), (call) async {
      display.add(call.arguments);
      return null;
    });
    await show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showBookSlideshow(context),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    // A phone upright, lying down, and a computer.
    for (final size in const [
      Size(340, 740),
      Size(740, 340),
      Size(1600, 900)
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.text('Line 3.'), findsOneWidget);
      expect(find.text('Line 4.'), findsNothing);
      expect(find.text('Bob'), findsOneWidget);
      for (final part in ['Illustration', 'Personnages', 'Texte']) {
        await tester.tap(find.widgetWithText(FilterChip, part));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Pause'), findsOneWidget);
        expect(find.byType(Slider), findsOneWidget);
      }
      expect(find.text('Line 3.'), findsNothing);
      expect(find.text('Bob'), findsNothing);
      // The words alone: the text to scroll, with what comes next.
      await tester.tap(find.widgetWithText(FilterChip, 'Texte'));
      await tester.pumpAndSettle();
      expect(find.text('Line 4.'), findsOneWidget);
      for (final part in ['Illustration', 'Personnages']) {
        await tester.tap(find.widgetWithText(FilterChip, part));
      }
      await tester.pumpAndSettle();
    }
    expect(display, [
      {'fullScreen': true, 'awake': true},
    ]);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(display.last, {'fullScreen': false, 'awake': false});
  });

  test('a name is tied to its character from its own moment on', () {
    final guide = BookGuide.parse(jsonEncode({
      'version': 1,
      'characters': [
        for (final (id, from, names) in [
          ('father', 0, {'Tuek': 0, 'Secret': 5000}),
          ('son', 9000, {'Tuek': 9000}),
        ])
          {
            'id': id,
            'names': names,
            'states': [
              {'fromMs': from, 'name': id, 'text': ''},
            ],
          },
      ],
    }));
    expect(guide.namesAt(100), {'Tuek': 'father'});
    expect(guide.namesAt(6000), {'Tuek': 'father', 'Secret': 'father'});
    expect(guide.namesAt(9000), {'Tuek': 'son', 'Secret': 'father'});
  });

  test('word times that do not fit the line are left out', () {
    final text = BookText.parse('{"lines":[[1000,"one two",[0,500]],'
        '[2000,"one two",[0]],[3000,"one"]]}');
    expect(text.lines.map((line) => line.wordsMs), [
      [1000, 1500],
      isEmpty,
      isEmpty,
    ]);
  });

  test('a mystery character gets the portrait of who they are, once revealed',
      () {
    final guide = BookGuide.parse(jsonEncode({
      'version': 1,
      'characters': [
        {
          'id': 'mask',
          'states': [
            {'fromMs': 0, 'name': 'Mask', 'text': '?'},
            {'fromMs': 9000, 'name': 'Mask', 'text': 'Ana', 'sameAs': 'ana'},
          ],
        },
        {
          'id': 'ana',
          'avatar': 'AAAA',
          'image': 'ana.jpg',
          'states': [
            {'fromMs': 0, 'name': 'Ana', 'text': 'Ana'},
          ],
        },
      ],
    }));
    GuideCharacter mask(int ms) => guide
        .at(ms)
        .characters
        .singleWhere((known) => known.character.id == 'mask')
        .character;
    expect((mask(8999).image, mask(8999).avatar), (null, null));
    expect(mask(9000).image, 'ana.jpg');
    expect(mask(9000).avatar, isNotNull);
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

  test('tells who speaks, and no one between two voices', () {
    final guide = BookGuide.parse(jsonEncode({
      'version': 1,
      'voices': [
        [3000, 4000, 'bob'],
        [1000, 2000, 'ana'],
        ['broken'],
      ],
    }));
    expect(
      [0, 1000, 1999, 2000, 3500, 4000].map(guide.speakerAt),
      [null, 'ana', 'ana', null, 'bob', null],
    );
  });

  test('a conversation ends with its chapter', () {
    final guide = BookGuide.parse(jsonEncode({
      'version': 1,
      'recaps': [
        {'fromMs': 5000, 'chapter': 1, 'text': ''},
      ],
      'characters': [
        for (final id in ['ana', 'bob'])
          {
            'id': id,
            'states': [
              {'fromMs': 0, 'name': id, 'text': ''},
            ],
          },
      ],
      'voices': [
        [1000, 2000, 'bob'],
        [3000, 4000, 'ana'],
        [6000, 7000, 'bob'],
      ],
    }));
    expect(guide.talkingAt(500), isEmpty);
    expect(guide.talkingAt(4500), ['ana', 'bob']);
    expect(guide.talkingAt(5500), isEmpty);
    expect(guide.talkingAt(6500), ['bob']);
  });

  testWidgets('marks the dead once their death is told', (tester) async {
    await show(
      tester,
      Builder(
          builder: (context) =>
              BookSceneFaces(track: context.watch<PlayerProvider>().current!)),
    );
    audio.emitPosition(const Duration(seconds: 699));
    await tester.pumpAndSettle();
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('†'), findsNothing);
    audio.emitPosition(const Duration(seconds: 701));
    await tester.pumpAndSettle();
    expect(find.text('†'), findsOneWidget);
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    expect(find.text('Gone'), findsOneWidget);
    expect(find.text('†'), findsOneWidget);
  });

  testWidgets('lights up the face of the one who speaks', (tester) async {
    await show(
      tester,
      Builder(
          builder: (context) =>
              BookSceneFaces(track: context.watch<PlayerProvider>().current!)),
    );
    bool lit() => tester
        .widgetList<Semantics>(find.ancestor(
            of: find.text('Bob'), matching: find.byType(Semantics)))
        .any((item) => item.properties.selected ?? false);
    expect(lit(), isFalse);
    audio.emitPosition(const Duration(seconds: 41));
    await tester.pumpAndSettle();
    expect(lit(), isTrue);
    expect(find.text('Ana'), findsNothing);
    // Someone who is not in the picture speaks: their face joins the others,
    // and leaves a while after their last words.
    audio.emitPosition(const Duration(seconds: 43));
    await tester.pumpAndSettle();
    expect(lit(), isFalse);
    expect(find.text('Ana'), findsOneWidget);
    audio.emitPosition(const Duration(seconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsOneWidget);
    audio.emitPosition(const Duration(seconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsNothing);
    expect(find.text('Bob'), findsOneWidget);
    // Where the guide tells who is there, silent ones show, and the one drawn
    // in the picture but gone does not.
    for (final (seconds, there) in [
      (505, ['Ana', 'Zed']),
      (515, <String>[]),
      (525, ['Bob', 'Zed']),
    ]) {
      audio.emitPosition(Duration(seconds: seconds));
      await tester.pumpAndSettle();
      for (final name in ['Ana', 'Bob', 'Zed']) {
        expect(find.text(name),
            there.contains(name) ? findsOneWidget : findsNothing,
            reason: '$name at $seconds s');
      }
    }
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
