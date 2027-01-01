import 'dart:convert';

/// The words of an audiobook, each line dated by when it starts being read.
class BookText {
  const BookText(this.lines);

  factory BookText.parse(String source) => BookText([
        for (final line in (jsonDecode(source) as Map)['lines'] as List)
          (
            fromMs: ((line as List)[0] as num).toInt(),
            text: line[1] as String,
          ),
      ]..sort((a, b) => a.fromMs.compareTo(b.fromMs)));

  final List<({int fromMs, String text})> lines;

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
