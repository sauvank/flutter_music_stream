import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/book_guide.dart';
import '../models/music_track.dart';
import '../providers/book_guide_provider.dart';
import '../providers/player_provider.dart';
import 'book_scene.dart';
import 'heard_so_far.dart';

Future<void> showBookGuideSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const FractionallySizedBox(
        heightFactor: .88,
        child: BookGuidePanel(),
      ),
    );

/// Recap and characters of the current audiobook, up to where it is heard.
class BookGuidePanel extends StatefulWidget {
  const BookGuidePanel({super.key});

  @override
  State<BookGuidePanel> createState() => _BookGuidePanelState();
}

enum _Tab { story, characters, scenes }

class _BookGuidePanelState extends State<BookGuidePanel> {
  _Tab _tab = _Tab.story;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final track =
        context.select<PlayerProvider, MusicTrack?>((player) => player.current);
    final guide = context.watch<BookGuideProvider>().guideOf(track);
    if (track == null || guide == null) return const SizedBox.shrink();
    final tab = _tab == _Tab.scenes && guide.scenes.isEmpty ? _Tab.story : _tab;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SegmentedButton<_Tab>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: _Tab.story, label: Text(l10n.guideStory)),
              ButtonSegment(
                  value: _Tab.characters, label: Text(l10n.guideCharacters)),
              if (guide.scenes.isNotEmpty)
                ButtonSegment(
                    value: _Tab.scenes, label: Text(l10n.guideScenes)),
            ],
            selected: {tab},
            onSelectionChanged: (value) => setState(() => _tab = value.single),
          ),
        ),
        Expanded(
          child: HeardSoFar(
            track: track,
            guide: guide,
            builder: (view) {
              final empty = switch (tab) {
                _Tab.story => view.recaps.isEmpty,
                _Tab.characters => view.characters.isEmpty,
                _Tab.scenes => view.scenes.isEmpty,
              };
              if (empty) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(l10n.guideTooEarly, textAlign: TextAlign.center),
                );
              }
              return switch (tab) {
                _Tab.story => _Story(view: view),
                _Tab.characters => _Characters(view: view),
                _Tab.scenes => _Scenes(track: track, view: view),
              };
            },
          ),
        ),
      ],
    );
  }
}

class _Story extends StatelessWidget {
  const _Story({required this.view});
  final BookGuideView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final story = view.story;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        // The last chapter first: it is what one comes back for.
        _Section(
          title: l10n.guideLastChapter,
          text: view.recaps.first.text,
        ),
        if (story != null)
          _Section(title: l10n.guideStorySoFar, text: story.text),
        if (view.recaps.length > 1)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            title: Text(l10n.guideByChapter),
            children: [
              for (final recap in view.recaps.skip(1))
                _Section(
                  title: recap.chapter == null
                      ? null
                      : l10n.chapterDefault(recap.chapter!),
                  text: recap.text,
                ),
            ],
          ),
      ],
    );
  }
}

class _Scenes extends StatelessWidget {
  const _Scenes({required this.track, required this.view});
  final MusicTrack track;
  final BookGuideView view;

  @override
  Widget build(BuildContext context) => ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: view.scenes.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) => AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: GestureDetector(
              onTap: () => showBookScenes(context, track, view.scenes, index),
              child: BookSceneImage(
                track: track,
                scene: view.scenes[index],
                placeholder: ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
              ),
            ),
          ),
        ),
      );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.text});
  final String? title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Text(title!,
                style: theme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
          ],
          SelectableText(text, style: theme.bodyMedium?.copyWith(height: 1.5)),
        ],
      ),
    );
  }
}

class _Characters extends StatelessWidget {
  const _Characters({required this.view});
  final BookGuideView view;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: view.characters.length,
      itemBuilder: (context, index) {
        final (:character, :state) = view.characters[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Avatar(character: character, name: state.name),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(state.name,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    if (state.role.isNotEmpty)
                      Text(state.role,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: theme.colorScheme.primary)),
                    const SizedBox(height: 4),
                    Text(state.text,
                        style:
                            theme.textTheme.bodyMedium?.copyWith(height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.character, required this.name});
  final GuideCharacter character;
  final String name;

  static const _size = 64.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatar = character.avatar;
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    final placeholder = Container(
      width: _size,
      height: _size,
      alignment: Alignment.center,
      color: colors.secondaryContainer,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: colors.onSecondaryContainer,
        ),
      ),
    );
    return ExcludeSemantics(
      child: ClipOval(
        child: avatar == null
            ? placeholder
            : Image.memory(
                avatar,
                width: _size,
                height: _size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => placeholder,
              ),
      ),
    );
  }
}
