import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/book_guide.dart';
import '../models/book_text.dart';
import '../models/music_track.dart';
import '../providers/book_guide_provider.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import 'book_characters.dart';

/// The words of the book, following the voice. Goes back as far as wanted,
/// but no further than the next few lines.
class BookTextView extends StatefulWidget {
  const BookTextView(
      {super.key,
      required this.track,
      required this.guide,
      required this.file,
      this.fontSize});
  final MusicTrack track;
  final BookGuide guide;
  final String file;
  final double? fontSize;

  @override
  State<BookTextView> createState() => _BookTextViewState();
}

class _BookTextViewState extends State<BookTextView> {
  /// Enough to read along, not to learn what comes next.
  static const _ahead = 45 * 1000;

  final _scroll = ScrollController();
  final _centre = const ValueKey('current');
  var _currentKey = GlobalKey();
  late final PlayerProvider _player = context.read<PlayerProvider>();
  BookText? _text;
  Object? _error;
  int _index = -1;
  bool _following = true;

  late final _names = _Names(widget.track, widget.guide);

  @override
  void initState() {
    super.initState();
    _player.positionListenable.addListener(_move);
    _load();
  }

  @override
  void dispose() {
    _player.positionListenable.removeListener(_move);
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final text = await context
          .read<BookGuideProvider>()
          .text(widget.track, widget.file);
      if (!mounted) return;
      setState(() {
        _text = text;
        _index = text.indexAt(_position);
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  int get _position => _positionOf(context, _player, widget.track);

  void _move() {
    final text = _text;
    if (text == null) return;
    final next = text.indexAt(_position);
    if (next == _index) return;
    final height = _currentKey.currentContext?.size?.height;
    final stepped = next == _index + 1 && height != null;
    setState(() {
      _index = next;
      _currentKey = GlobalKey();
    });
    if (!_scroll.hasClients) return;
    // The list starts at the current line: what was there is now just above.
    if (stepped) _scroll.jumpTo(_scroll.offset - height);
    if (!_following) return;
    if (stepped) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
    } else {
      _scroll.jumpTo(0);
    }
  }

  void _follow() {
    setState(() => _following = true);
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = _text;
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.guideTextFailed, textAlign: TextAlign.center),
          TextButton(onPressed: _load, child: Text(l10n.guideTextRetry)),
        ]),
      );
    }
    if (text == null) return const Center(child: CircularProgressIndicator());
    if (_index < 0) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(l10n.guideTooEarly, textAlign: TextAlign.center),
      );
    }
    _names.update(_position);
    final last = text.indexAt(text.lines[_index].fromMs + _ahead);
    return Stack(children: [
      NotificationListener<UserScrollNotification>(
        onNotification: (scroll) {
          if (scroll.direction != ScrollDirection.idle && _following) {
            setState(() => _following = false);
          }
          return false;
        },
        child: CustomScrollView(
          controller: _scroll,
          center: _centre,
          anchor: .3,
          slivers: [
            SliverList.builder(
              itemCount: _index,
              itemBuilder: (_, index) => _line(text, _index - 1 - index),
            ),
            SliverToBoxAdapter(
              key: _centre,
              child: KeyedSubtree(key: _currentKey, child: _line(text, _index)),
            ),
            SliverList.builder(
              itemCount: last - _index,
              itemBuilder: (_, index) => _line(text, _index + 1 + index),
            ),
          ],
        ),
      ),
      if (!_following)
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: _follow,
              icon: const Icon(Icons.my_location_rounded),
              label: Text(l10n.guideTextFollow),
            ),
          ),
        ),
    ]);
  }

  Widget _line(BookText text, int index) {
    final line = text.lines[index];
    final colors = Theme.of(context).colorScheme;
    final current = index == _index;
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(
          height: 1.5,
          fontSize: widget.fontSize,
          color: current
              ? colors.onSurface
              : colors.onSurface.withValues(alpha: .5),
          fontWeight: current ? FontWeight.w600 : FontWeight.w400,
        );
    return InkWell(
      onTap: () {
        _player.seek(Duration(milliseconds: line.fromMs));
        setState(() => _following = true);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: _LineText(
          line: line,
          names: _names.any,
          onName: (name) => _names.open(context, name, _position),
          position: current && line.wordsMs.isNotEmpty ? () => _position : null,
          style: style,
        ),
      ),
    );
  }
}

/// A book not opened yet stands at 0:00: its bookmark tells better.
int _positionOf(BuildContext context, PlayerProvider player, MusicTrack track) {
  final position = player.positionListenable.value.inMilliseconds;
  if (position > 0) return position;
  final library = context.read<LibraryProvider>();
  return (library.trackById(track.id) ?? track).lastPositionMs;
}

/// Names of the characters met so far, and whom they stand for.
class _Names {
  _Names(this.track, this.guide);
  final MusicTrack track;
  final BookGuide guide;
  Map<String, String> _ids = const {};

  /// Finds any of them in a text.
  RegExp? any;

  void update(int positionMs) {
    final names = guide.namesAt(positionMs);
    if (mapEquals(names, _ids)) return;
    _ids = names;
    // Longest first: « Liet-Kynes » is not « Liet ».
    final choice = (names.keys.toList()
          ..sort((a, b) => b.length.compareTo(a.length)))
        .map(RegExp.escape)
        .join('|');
    any = names.isEmpty
        ? null
        : RegExp('(?<![\\p{L}\\p{N}-])(?:$choice)(?![\\p{L}\\p{N}-])',
            unicode: true);
  }

  void open(BuildContext context, String name, int positionMs) {
    final known = guide.at(positionMs).characters;
    final index = known.indexWhere((one) => one.character.id == _ids[name]);
    if (index >= 0) showBookCharacters(context, track, known, index);
  }
}

/// Only the line being read, like a subtitle.
class BookTextCaption extends StatefulWidget {
  const BookTextCaption({
    super.key,
    required this.track,
    required this.guide,
    required this.file,
    required this.fontSize,
  });
  final MusicTrack track;
  final BookGuide guide;
  final String file;
  final double fontSize;

  @override
  State<BookTextCaption> createState() => _BookTextCaptionState();
}

class _BookTextCaptionState extends State<BookTextCaption> {
  late final _player = context.read<PlayerProvider>();
  late final _names = _Names(widget.track, widget.guide);
  BookText? _text;
  bool _failed = false;
  int _index = -1;

  int get _position => _positionOf(context, _player, widget.track);

  @override
  void initState() {
    super.initState();
    _player.positionListenable.addListener(_move);
    _load();
  }

  @override
  void dispose() {
    _player.positionListenable.removeListener(_move);
    super.dispose();
  }

  Future<void> _load() async {
    BookText? text;
    try {
      text = await context
          .read<BookGuideProvider>()
          .text(widget.track, widget.file);
    } catch (error) {
      debugPrint('Book text unavailable: ${error.runtimeType}');
    }
    if (!mounted) return;
    setState(() {
      _text = text;
      _failed = text == null;
      _index = text?.indexAt(_position) ?? -1;
    });
  }

  void _move() {
    final next = _text?.indexAt(_position) ?? -1;
    if (next != _index) setState(() => _index = next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_failed) {
      return TextButton(
        onPressed: () {
          setState(() => _failed = false);
          _load();
        },
        child: Text('${l10n.guideTextFailed} ${l10n.guideTextRetry}'),
      );
    }
    final text = _text;
    if (text == null || _index < 0) return const SizedBox.shrink();
    _names.update(_position);
    final line = text.lines[_index];
    return _LineText(
      line: line,
      names: _names.any,
      onName: (name) => _names.open(context, name, _position),
      position: line.wordsMs.isEmpty ? null : () => _position,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: widget.fontSize,
        height: 1.4,
        fontWeight: FontWeight.w600,
        shadows: const [Shadow(blurRadius: 6)],
      ),
    );
  }
}

/// One line, where names open the card of their character. While it is being
/// read, each word lights up as the voice says it: only the colours change, so
/// that the text never moves.
class _LineText extends StatefulWidget {
  const _LineText({
    required this.line,
    required this.names,
    required this.onName,
    required this.position,
    required this.style,
  });
  final BookLine line;
  final RegExp? names;
  final ValueChanged<String> onName;

  /// Null when the words are not to be followed.
  final int Function()? position;
  final TextStyle? style;

  @override
  State<_LineText> createState() => _LineTextState();
}

class _LineTextState extends State<_LineText> {
  /// The position comes five times a second: half of that makes up for it.
  static const _early = 100;

  late final _clock = context.read<PlayerProvider>().positionListenable;
  late ({int start, int end})? _word = _now;
  List<({int start, int end, TapGestureRecognizer tap})> _links = const [];

  ({int start, int end})? get _now {
    final position = widget.position;
    return position == null
        ? null
        : BookText.wordAt(widget.line, position() + _early);
  }

  @override
  void initState() {
    super.initState();
    _clock.addListener(_move);
    _findNames();
  }

  @override
  void didUpdateWidget(_LineText old) {
    super.didUpdateWidget(old);
    _word = _now;
    if (old.names != widget.names || old.line != widget.line) {
      _forgetNames();
      _findNames();
    }
  }

  @override
  void dispose() {
    _clock.removeListener(_move);
    _forgetNames();
    super.dispose();
  }

  void _findNames() {
    final names = widget.names;
    _links = [
      if (names != null)
        for (final name in names.allMatches(widget.line.text))
          (
            start: name.start,
            end: name.end,
            tap: TapGestureRecognizer()..onTap = () => widget.onName(name[0]!),
          ),
    ];
  }

  void _forgetNames() {
    for (final link in _links) {
      link.tap.dispose();
    }
  }

  void _move() {
    final word = _now;
    if (word != _word) setState(() => _word = word);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = widget.line.text;
    final word = _word ?? (start: 0, end: 0);
    final cuts = {
      0,
      text.length,
      word.start,
      word.end,
      for (final link in _links) ...[link.start, link.end],
    }.toList()
      ..sort();
    TextSpan piece(int start, int end) {
      final link = _links
          .where((link) => link.start <= start && end <= link.end)
          .firstOrNull;
      final lit = word.start <= start && end <= word.end;
      return TextSpan(
        text: text.substring(start, end),
        recognizer: link?.tap,
        style: TextStyle(
          color: lit
              ? colors.onPrimary
              : widget.position != null && start >= word.end
                  ? colors.onSurface.withValues(alpha: .5)
                  : null,
          backgroundColor: lit ? colors.primary : null,
          shadows: lit ? const [] : null,
          decoration: link == null ? null : TextDecoration.underline,
          decorationStyle: TextDecorationStyle.dotted,
          decorationColor: lit ? colors.onPrimary : colors.primary,
        ),
      );
    }

    return Text.rich(
      TextSpan(children: [
        for (var i = 1; i < cuts.length; i++) piece(cuts[i - 1], cuts[i]),
      ]),
      style: widget.style,
    );
  }
}
