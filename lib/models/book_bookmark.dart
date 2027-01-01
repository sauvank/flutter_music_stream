/// A moment of an audiobook worth coming back to, with an optional note.
class BookBookmark {
  const BookBookmark({
    required this.id,
    required this.trackId,
    required this.positionMs,
    required this.updatedAt,
    this.note = '',
    this.deleted = false,
  });

  factory BookBookmark.fromJson(Map<String, Object?> json) => BookBookmark(
        id: json['id']! as String,
        trackId: json['track']! as String,
        positionMs: (json['positionMs']! as num).toInt(),
        note: json['note'] as String? ?? '',
        updatedAt: DateTime.parse(json['updatedAt']! as String),
        deleted: json['deleted'] as bool? ?? false,
      );

  final String id;
  final String trackId;
  final int positionMs;
  final String note;
  final DateTime updatedAt;

  /// Kept once deleted, for the other devices to delete it too.
  final bool deleted;

  Map<String, Object?> toJson() => {
        'id': id,
        'track': trackId,
        'positionMs': positionMs,
        if (note.isNotEmpty) 'note': note,
        'updatedAt': updatedAt.toIso8601String(),
        if (deleted) 'deleted': true,
      };

  /// The latest version of each, whichever device wrote it.
  static Map<String, BookBookmark> merge(
    Map<String, BookBookmark> a,
    Map<String, BookBookmark> b,
  ) {
    final merged = {...a};
    for (final item in b.values) {
      final known = merged[item.id];
      if (known == null ||
          item.updatedAt.isAfter(known.updatedAt) ||
          // The same answer on every device.
          item.updatedAt.isAtSameMomentAs(known.updatedAt) &&
              item.deleted &&
              !known.deleted) {
        merged[item.id] = item;
      }
    }
    return {for (final id in merged.keys.toList()..sort()) id: merged[id]!};
  }
}
