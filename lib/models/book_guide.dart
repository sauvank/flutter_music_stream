import 'dart:convert';
import 'dart:typed_data';

/// What an audiobook has told so far: recaps and characters, each one dated
/// by the moment of the recording from which it gives nothing away.
class BookGuide {
  const BookGuide({
    this.story = const [],
    this.recaps = const [],
    this.characters = const [],
  });

  /// Reads the file prepared for a book; entries are put in listening order.
  factory BookGuide.parse(String source) {
    final json = jsonDecode(source) as Map<String, Object?>;
    final version = json['version'];
    if (version != 1) throw FormatException('Unknown guide version: $version');
    List<T> read<T>(String key, T Function(Map<String, Object?>) item) => [
          for (final value in json[key] as List<Object?>? ?? const [])
            item((value! as Map).cast<String, Object?>()),
        ];
    return BookGuide(
      story: read('story', GuideRecap.fromJson)..sort(_byTime),
      recaps: read('recaps', GuideRecap.fromJson)..sort(_byTime),
      characters: read('characters', GuideCharacter.fromJson),
    );
  }

  static int _byTime(GuideRecap a, GuideRecap b) =>
      a.fromMs.compareTo(b.fromMs);

  /// The whole story up to some milestones; only the last one matters.
  final List<GuideRecap> story;

  /// One recap per finished chapter.
  final List<GuideRecap> recaps;
  final List<GuideCharacter> characters;

  /// Everything known at [positionMs], and nothing that comes later.
  BookGuideView at(int positionMs) {
    final past = story.where((item) => item.fromMs <= positionMs).lastOrNull;
    final known = [
      for (final character in characters)
        if (character.at(positionMs) case final state?)
          (character: character, state: state),
    ]..sort((a, b) => b.state.fromMs.compareTo(a.state.fromMs));
    return BookGuideView(
      story: past,
      recaps: [
        for (final item in recaps.reversed)
          if (item.fromMs <= positionMs) item,
      ],
      characters: known,
    );
  }

  /// Changes only when [at] would, to rebuild no more than needed.
  int revisionAt(int positionMs) {
    bool past(int fromMs) => fromMs <= positionMs;
    return story.where((item) => past(item.fromMs)).length +
        recaps.where((item) => past(item.fromMs)).length +
        characters
            .expand((character) => character.states)
            .where((state) => past(state.fromMs))
            .length;
  }
}

/// The part of a [BookGuide] that can be shown at one position.
class BookGuideView {
  const BookGuideView({
    required this.story,
    required this.recaps,
    required this.characters,
  });
  final GuideRecap? story;

  /// Most recent first.
  final List<GuideRecap> recaps;

  /// Those with the latest news first.
  final List<({GuideCharacter character, GuideCharacterState state})>
      characters;

  bool get isEmpty => story == null && recaps.isEmpty && characters.isEmpty;
}

class GuideRecap {
  const GuideRecap({required this.fromMs, required this.text, this.chapter});

  factory GuideRecap.fromJson(Map<String, Object?> json) => GuideRecap(
        fromMs: (json['fromMs']! as num).toInt(),
        chapter: (json['chapter'] as num?)?.toInt(),
        text: json['text']! as String,
      );

  final int fromMs;
  final int? chapter;
  final String text;
}

class GuideCharacter {
  const GuideCharacter({required this.id, required this.states, this.avatar});

  factory GuideCharacter.fromJson(Map<String, Object?> json) {
    final avatar = json['avatar'] as String?;
    return GuideCharacter(
      id: json['id']! as String,
      avatar: avatar == null ? null : base64Decode(avatar),
      states: [
        for (final item in json['states']! as List<Object?>)
          GuideCharacterState.fromJson((item! as Map).cast<String, Object?>()),
      ]..sort((a, b) => a.fromMs.compareTo(b.fromMs)),
    );
  }

  final String id;
  final Uint8List? avatar;

  /// What is known of the character as the book goes on. Each replaces the
  /// one before, name included: some only reveal theirs late.
  final List<GuideCharacterState> states;

  /// Null until the character has appeared.
  GuideCharacterState? at(int positionMs) =>
      states.where((state) => state.fromMs <= positionMs).lastOrNull;
}

class GuideCharacterState {
  const GuideCharacterState({
    required this.fromMs,
    required this.name,
    required this.text,
    this.role = '',
  });

  factory GuideCharacterState.fromJson(Map<String, Object?> json) =>
      GuideCharacterState(
        fromMs: (json['fromMs']! as num).toInt(),
        name: json['name']! as String,
        role: json['role'] as String? ?? '',
        text: json['text']! as String,
      );

  final int fromMs;
  final String name;
  final String role;
  final String text;
}
