import 'dart:convert';

/// The words of an audiobook, each line dated by when it starts being read.
typedef BookLine = ({int fromMs, String text, List<int> wordsMs});

class BookText {
  const BookText(this.lines);

  factory BookText.parse(String source) => BookText([
        for (final line in (jsonDecode(source) as Map)['lines'] as List)
          (
            fromMs: ((line as List)[0] as num).toInt(),
            text: line[1] as String,
            wordsMs: _words(line),
          ),
      ]..sort((a, b) => a.fromMs.compareTo(b.fromMs)));

  final List<BookLine> lines;

  static final _word = RegExp(r'\S+');

  /// When each word starts, given as delays from the start of the line. Left
  /// out when they don't fit the text: the line is then followed as a whole.
  static List<int> _words(List<dynamic> line) {
    if (line.length < 3) return const [];
    final from = (line[0] as num).toInt();
    final delays = (line[2] as List).cast<num>();
    return delays.length == _word.allMatches(line[1] as String).length
        ? [for (final delay in delays) from + delay.toInt()]
        : const [];
  }

  /// Where the word being read stands in the text of [line], or null before
  /// the first one or without word times. A quotation mark shares the time of
  /// the word it goes with, and is lit with it.
  static ({int start, int end})? wordAt(BookLine line, int positionMs) {
    final times = line.wordsMs;
    final last = times.lastIndexWhere((time) => time <= positionMs);
    if (last < 0) return null;
    final first = times.indexOf(times[last]);
    final words = _word.allMatches(line.text).toList();
    return (start: words[first].start, end: words[last].end);
  }

  /// The line being read at [positionMs], or -1 before the first.
  int indexAt(int positionMs) {
    var (low, high) = (0, lines.length);
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (lines[middle].fromMs <= positionMs) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low - 1;
  }
}
