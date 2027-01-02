import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/book_guide.dart';
import '../models/music_track.dart';
import '../providers/book_guide_provider.dart';
import '../providers/player_provider.dart';
import 'book_scene.dart';
import 'heard_so_far.dart';

typedef KnownCharacter = ({
  GuideCharacter character,
  GuideCharacterState state
});

/// Photos of the characters met so far; each opens its card full screen.
class BookCharactersGrid extends StatelessWidget {
  const BookCharactersGrid(
      {super.key, required this.track, required this.view});
  final MusicTrack track;
  final BookGuideView view;

  @override
  Widget build(BuildContext context) => GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 200,
          childAspectRatio: .8,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: view.characters.length,
        itemBuilder: (context, index) {
          final known = view.characters[index];
          return Semantics(
            button: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Avatar(known: known),
                  _Caption(state: known.state, compact: true),
                  if (known.state.dead) const _DeadMark(size: 30, inset: 8),
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: () => showBookCharacters(
                          context, track, view.characters, index),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

/// Faces of the characters there at this moment of the story; each opens its card.
class BookSceneFaces extends StatelessWidget {
  const BookSceneFaces({super.key, required this.track});
  final MusicTrack track;

  @override
  Widget build(BuildContext context) {
    final guide = context.watch<BookGuideProvider>().guideOf(track);
    if (guide == null) return const SizedBox.shrink();
    return HeardSoFar(
      track: track,
      guide: guide,
      builder: (view) => _Conversation(
        guide: guide,
        builder: (cast, talking, speaker) {
          final present = view.present(cast, talking);
          if (present.isEmpty) return const SizedBox.shrink();
          final heard = present.any((known) => known.character.id == speaker);
          return Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (index, known) in present.indexed)
                  _Face(
                    key: ValueKey(known.character.id),
                    known: known,
                    speaking: heard ? speaker == known.character.id : null,
                    onTap: () =>
                        showBookCharacters(context, track, present, index),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Who is there, who takes part in the conversation, and who is speaking (null
/// while the narrator does). Rebuilds when that changes, not on every tick.
class _Conversation extends StatefulWidget {
  const _Conversation({required this.guide, required this.builder});
  final BookGuide guide;
  final Widget Function(
    List<String>? cast,
    List<String> talking,
    String? speaker,
  ) builder;

  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  late final _position = context.read<PlayerProvider>().positionListenable;
  List<String>? _cast;
  List<String> _talking = const [];
  String? _speaker;

  /// Whether anything changed.
  bool _update() {
    final now = _position.value.inMilliseconds;
    final cast = widget.guide.castAt(now);
    final speaker = widget.guide.speakerAt(now);
    // Someone gone must not stay for having spoken a moment ago.
    final talking = cast == null
        ? widget.guide.talkingAt(now)
        : [if (speaker != null) speaker];
    if (speaker == _speaker &&
        listEquals(cast, _cast) &&
        listEquals(talking, _talking)) {
      return false;
    }
    _cast = cast;
    _talking = talking;
    _speaker = speaker;
    return true;
  }

  @override
  void initState() {
    super.initState();
    _update();
    _position.addListener(_move);
  }

  @override
  void didUpdateWidget(_Conversation old) {
    super.didUpdateWidget(old);
    _update();
  }

  @override
  void dispose() {
    _position.removeListener(_move);
    super.dispose();
  }

  void _move() {
    if (_update()) setState(() {});
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(_cast, _talking, _speaker);
}

/// A face and its name. [speaking] lights it up, or dims it while another one
/// speaks; null leaves it as it is. Nothing around it moves.
class _Face extends StatelessWidget {
  const _Face({
    super.key,
    required this.known,
    required this.speaking,
    required this.onTap,
  });
  final KnownCharacter known;
  final bool? speaking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final lit = speaking ?? false;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Semantics(
      selected: lit,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedOpacity(
          duration: duration,
          opacity: speaking == false ? 0.55 : 1,
          child: SizedBox(
            width: 72,
            child: Column(children: [
              AnimatedScale(
                duration: duration,
                scale: lit ? 1.12 : 1,
                child: AnimatedContainer(
                  duration: duration,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: lit ? 0.7 : 0),
                        blurRadius: 14,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  foregroundDecoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accent.withValues(alpha: lit ? 1 : 0),
                      width: 2.5,
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: 48,
                    child: Stack(fit: StackFit.expand, children: [
                      ClipOval(child: _Avatar(known: known, initialSize: 22)),
                      if (known.state.dead) const _DeadMark(size: 19, inset: 0),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                known.state.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  height: 1.15,
                  color: lit ? accent : null,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Cards of [characters] to swipe through, opened on [index]. Holds only what
/// was known when opened.
Future<void> showBookCharacters(
  BuildContext context,
  MusicTrack track,
  List<KnownCharacter> characters,
  int index,
) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) =>
            _Cards(track: track, characters: characters, index: index),
      ),
    );

class _Cards extends StatefulWidget {
  const _Cards({
    required this.track,
    required this.characters,
    required this.index,
  });
  final MusicTrack track;
  final List<KnownCharacter> characters;
  final int index;

  @override
  State<_Cards> createState() => _CardsState();
}

class _CardsState extends State<_Cards> {
  late final _pages = PageController(initialPage: widget.index);
  late int _index = widget.index;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int index) {
    if (index < 0 || index >= widget.characters.length) return;
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final last = widget.characters.length - 1;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _go(_index - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _go(_index + 1),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                PageView.builder(
                  controller: _pages,
                  itemCount: widget.characters.length,
                  onPageChanged: (index) => setState(() => _index = index),
                  itemBuilder: (context, index) => Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: _Card(
                        track: widget.track,
                        known: widget.characters[index],
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: IconButton.filledTonal(
                      tooltip:
                          MaterialLocalizations.of(context).closeButtonTooltip,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ),
                // Swiping is enough on a phone, where these would cover the card.
                if (MediaQuery.sizeOf(context).width >= 720) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: l10n.guideCharacterPrevious,
                      iconSize: 40,
                      onPressed: _index == 0 ? null : () => _go(_index - 1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      tooltip: l10n.guideCharacterNext,
                      iconSize: 40,
                      onPressed: _index == last ? null : () => _go(_index + 1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.track, required this.known});
  final MusicTrack track;
  final KnownCharacter known;

  @override
  Widget build(BuildContext context) {
    final image = known.character.image;
    final avatar = _Avatar(known: known);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Leaves the start of the text in sight below the photo.
            SizedBox(
              height: constraints.maxHeight * .68,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    image == null
                        ? avatar
                        : BookSceneImage(
                            track: track, image: image, placeholder: avatar),
                    _Caption(state: known.state),
                    if (known.state.dead) const _DeadMark(size: 46, inset: 16),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 20, 8, 24),
              child: Text(
                known.state.text,
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Name and role over the bottom of a photo.
class _Caption extends StatelessWidget {
  const _Caption({required this.state, this.compact = false});
  final GuideCharacterState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        width: double.infinity,
        padding: compact
            ? const EdgeInsets.fromLTRB(10, 28, 10, 10)
            : const EdgeInsets.fromLTRB(20, 64, 20, 18),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black87],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              state.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: (compact ? text.titleSmall : text.headlineMedium)
                  ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
            ),
            if (state.role.isNotEmpty && !compact)
              Text(
                state.role,
                style: text.titleMedium?.copyWith(color: Colors.white70),
              ),
          ],
        ),
      ),
    );
  }
}

/// The dagger that marks the dead, in the top corner of their portrait.
class _DeadMark extends StatelessWidget {
  const _DeadMark({required this.size, required this.inset});
  final double size;
  final double inset;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topRight,
        child: Container(
          width: size,
          height: size,
          margin: EdgeInsets.all(inset),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black87,
            border: Border.all(color: Colors.white70, width: size / 24),
          ),
          child: Text(
            '†',
            semanticsLabel: context.l10n.guideDead,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: Colors.white,
              fontSize: size * .68,
              height: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
}

/// The small portrait held by the guide itself, or an initial without one.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.known, this.initialSize = 56});
  final KnownCharacter known;
  final double initialSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatar = known.character.avatar;
    final name = known.state.name;
    final placeholder = ColoredBox(
      color: colors.secondaryContainer,
      child: Center(
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: TextStyle(
            fontSize: initialSize,
            fontWeight: FontWeight.w800,
            color: colors.onSecondaryContainer,
          ),
        ),
      ),
    );
    return ExcludeSemantics(
      child: avatar == null
          ? placeholder
          : Image.memory(
              avatar,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => placeholder,
            ),
    );
  }
}
