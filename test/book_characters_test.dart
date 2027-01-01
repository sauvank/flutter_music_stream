import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/l10n/l10n.dart';
import 'package:music_reader_app/models/book_guide.dart';
import 'package:music_reader_app/models/music_track.dart';
import 'package:music_reader_app/widgets/book_characters.dart';

void main() {
  final guide = BookGuide.parse(jsonEncode({
    'version': 1,
    'characters': [
      for (final (id, ms) in [('Ana', 0), ('Bob', 0), ('Zed', 9000)])
        {
          'id': id,
          'states': [
            {'fromMs': ms, 'name': id, 'role': 'Role', 'text': 'About $id'},
          ],
        },
    ],
  }));
  final track = MusicTrack(
      id: 'x', title: 'x', uri: 'file:///x', addedAt: DateTime.utc(2026));

  for (final size in const [Size(360, 640), Size(1280, 720)]) {
    testWidgets('a photo opens its card, swiped only to known ones at $size',
        (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BookCharactersGrid(track: track, view: guide.at(5000)),
        ),
      ));
      expect(find.text('Zed'), findsNothing);

      await tester.tap(find.text('Ana'));
      await tester.pumpAndSettle();
      expect(find.text('About Ana'), findsOneWidget);

      for (var i = 0; i < 2; i++) {
        await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
        await tester.pumpAndSettle();
      }
      expect(find.text('About Bob'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(PageView), findsNothing);
    });
  }
}
