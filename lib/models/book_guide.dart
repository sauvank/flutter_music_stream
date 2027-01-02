import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// What an audiobook has told so far: recaps and characters, each one dated
/// by the moment of the recording from which it gives nothing away.
class BookGuide {
  const BookGuide({
    this.story = const [],
    this.recaps = const [],
    this.characters = const [],
    this.scenes = const [],
    this.words = const [],
    this.map,
    this.text,
    this.voices = const [],
    this.casts = const [],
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
      scenes: read('scenes', GuideScene.fromJson)
        ..sort((a, b) => a.fromMs.compareTo(b.fromMs)),
      words: read('words', GuideNote.fromJson),
      map: switch (json['map']) {
        final Map<Object?, Object?> map =>
          GuideMap.fromJson(map.cast<String, Object?>()),
        _ => null,
      },
      text: json['text'] as String?,
      voices: [
        for (final item in json['voices'] as List<Object?>? ?? const [])
          if (item case [final num from, final num to, final String who])
            (fromMs: from.toInt(), toMs: to.toInt(), who: who),
      ]..sort((a, b) => a.fromMs.compareTo(b.fromMs)),
      casts: [
        for (final item in json['casts'] as List<Object?>? ?? const [])
          if (item case [final num from, final List<Object?>? who])
            (fromMs: from.toInt(), who: who?.whereType<String>().toList()),
      ]..sort((a, b) => a.fromMs.compareTo(b.fromMs)),
    );
  }

  static int _byTime(GuideRecap a, GuideRecap b) =>
      a.fromMs.compareTo(b.fromMs);

  /// The whole story up to some milestones; only the last one matters.
  final List<GuideRecap> story;

  /// One recap per finished chapter.
  final List<GuideRecap> recaps;
  final List<GuideCharacter> characters;

  /// Pictures of the story, each one shown from its moment on.
  final List<GuideScene> scenes;

  /// Words of the book's own world.
  final List<GuideNote> words;
  final GuideMap? map;

  /// File of the words read aloud, in the same folder as the pictures.
  final String? text;

  /// When each character speaks aloud, by id; never two at once.
  final List<({int fromMs, int toMs, String who})> voices;

  /// Who is there, silent ones included, each time someone comes or goes.
  /// Null where the guide does not tell.
  final List<({int fromMs, List<String>? who})> casts;

  /// Ids of the characters there at [positionMs]; null when not told.
  List<String>? castAt(int positionMs) =>
      casts.where((cast) => cast.fromMs <= positionMs).lastOrNull?.who;

  /// Id of the character speaking at [positionMs]; null while the narrator
  /// tells the story, or when the guide does not know.
  String? speakerAt(int positionMs) {
    final voice = _lastVoice(positionMs);
    if (voice < 0 || positionMs >= voices[voice].toMs) return null;
    return voices[voice].who;
  }

  /// Ids of those taking part in the conversation at [positionMs]: they speak,
  /// or did a moment ago in the same chapter. In the order of the guide, so
  /// that faces do not change places.
  List<String> talkingAt(int positionMs) {
    // A recap comes when its chapter ends.
    final chapter = recaps
            .where((recap) => recap.fromMs <= positionMs)
            .lastOrNull
            ?.fromMs ??
        0;
    final since = max(chapter, positionMs - _conversationMs);
    final ids = <String>{};
    for (var i = _lastVoice(positionMs); i >= 0; i--) {
      if (voices[i].toMs <= since) break;
      ids.add(voices[i].who);
    }
    return [
      for (final character in characters)
        if (ids.contains(character.id)) character.id,
    ];
  }

  static const _conversationMs = 3 * 60 * 1000;

  /// Index of the last voice started at [positionMs], or -1.
  int _lastVoice(int positionMs) {
    var (low, high) = (0, voices.length);
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (voices[middle].fromMs <= positionMs) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low - 1;
  }

  /// Everything known at [positionMs], and nothing that comes later.
  BookGuideView at(int positionMs) {
    final past = story.where((item) => item.fromMs <= positionMs).lastOrNull;
    final known = [
      for (final character in characters)
        if (character.at(positionMs) case final state?)
          (character: _portrayed(character, state), state: state),
    ]..sort((a, b) => b.state.fromMs.compareTo(a.state.fromMs));
    return BookGuideView(
      story: past,
      recaps: [
        for (final item in recaps.reversed)
          if (item.fromMs <= positionMs) item,
      ],
      characters: known,
      scenes: [
        for (final scene in scenes.reversed)
          if (scene.fromMs <= positionMs) scene,
      ],
      words: _known(words, positionMs)
        ..sort((a, b) =>
            a.note.name.toLowerCase().compareTo(b.note.name.toLowerCase())),
      places: _known(map?.places ?? const <GuidePlace>[], positionMs)
        ..sort((a, b) =>
            b.note.states.first.fromMs.compareTo(a.note.states.first.fromMs)),
    );
  }

  /// Once [state] says who [character] really is, they show that portrait.
  GuideCharacter _portrayed(
    GuideCharacter character,
    GuideCharacterState state,
  ) {
    final real =
        characters.where((other) => other.id == state.sameAs).firstOrNull;
    return real == null
        ? character
        : GuideCharacter(
            id: character.id,
            states: character.states,
            names: character.names,
            avatar: real.avatar,
            image: real.image,
          );
  }

  static List<({T note, GuideRecap state})> _known<T extends GuideNote>(
    List<T> notes,
    int positionMs,
  ) =>
      [
        for (final note in notes)
          if (note.at(positionMs) case final state?) (note: note, state: state),
      ];

  /// Whom each name stands for at [positionMs], as character ids. A name can
  /// pass from one to another: the last to take it has it.
  Map<String, String> namesAt(int positionMs) {
    final taken = <String, ({int fromMs, String id})>{};
    for (final character in characters) {
      if (character.at(positionMs) == null) continue;
      for (final MapEntry(key: name, value: fromMs)
          in character.names.entries) {
        if (fromMs > positionMs) continue;
        if (fromMs < (taken[name]?.fromMs ?? 0)) continue;
        taken[name] = (fromMs: fromMs, id: character.id);
      }
    }
    return taken.map((name, who) => MapEntry(name, who.id));
  }

  /// Changes only when [at] would, to rebuild no more than needed.
  int revisionAt(int positionMs) {
    bool past(int fromMs) => fromMs <= positionMs;
    return story.where((item) => past(item.fromMs)).length +
        recaps.where((item) => past(item.fromMs)).length +
        characters
            .expand((character) => character.states)
            .where((state) => past(state.fromMs))
            .length +
        scenes.where((scene) => past(scene.fromMs)).length +
        [...words, ...?map?.places]
            .expand((note) => note.states)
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
    this.scenes = const [],
    this.words = const [],
    this.places = const [],
  });
  final GuideRecap? story;

  /// Most recent first.
  final List<GuideRecap> recaps;

  /// Those with the latest news first.
  final List<({GuideCharacter character, GuideCharacterState state})>
      characters;

  /// Most recent first.
  final List<GuideScene> scenes;

  /// In alphabetical order.
  final List<({GuideNote note, GuideRecap state})> words;

  /// Last discovered first.
  final List<({GuidePlace note, GuideRecap state})> places;

  bool get isEmpty =>
      story == null && recaps.isEmpty && characters.isEmpty && scenes.isEmpty;

  /// Characters of [cast], who are there; when it is not told, those of the
  /// latest picture. Then those of [talking] left out.
  List<({GuideCharacter character, GuideCharacterState state})> present(
    List<String>? cast,
    List<String> talking,
  ) =>
      [
        for (final id in {...?(cast ?? scenes.firstOrNull?.who), ...talking})
          ...characters.where((known) => known.character.id == id),
      ];
}

/// Something explained as the book goes on: each text replaces the last.
class GuideNote {
  const GuideNote({required this.name, required this.states});

  factory GuideNote.fromJson(Map<String, Object?> json) => GuideNote(
        name: json['name']! as String,
        states: _states(json),
      );

  static List<GuideRecap> _states(Map<String, Object?> json) => [
        for (final item in json['states']! as List<Object?>)
          GuideRecap.fromJson((item! as Map).cast<String, Object?>()),
      ]..sort((a, b) => a.fromMs.compareTo(b.fromMs));

  final String name;
  final List<GuideRecap> states;

  /// Null until the book has spoken of it.
  GuideRecap? at(int positionMs) =>
      states.where((state) => state.fromMs <= positionMs).lastOrNull;
}

/// A place, where [GuideMap.image] shows it: from 0 to 1 across and down.
class GuidePlace extends GuideNote {
  const GuidePlace({
    required super.name,
    required super.states,
    required this.x,
    required this.y,
  });

  factory GuidePlace.fromJson(Map<String, Object?> json) => GuidePlace(
        name: json['name']! as String,
        states: GuideNote._states(json),
        x: (json['x']! as num).toDouble().clamp(0, 1),
        y: (json['y']! as num).toDouble().clamp(0, 1),
      );

  final double x;
  final double y;
}

/// A map without any name on it: places appear as the book reaches them.
class GuideMap {
  const GuideMap(
      {required this.image, required this.ratio, this.places = const []});

  factory GuideMap.fromJson(Map<String, Object?> json) => GuideMap(
        image: json['image']! as String,
        ratio: (json['ratio'] as num? ?? 1).toDouble(),
        places: [
          for (final item in json['places'] as List<Object?>? ?? const [])
            GuidePlace.fromJson((item! as Map).cast<String, Object?>()),
        ],
      );

  final String image;

  /// Width over height of [image].
  final double ratio;
  final List<GuidePlace> places;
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

class GuideScene {
  const GuideScene({
    required this.fromMs,
    required this.image,
    this.who = const [],
  });

  factory GuideScene.fromJson(Map<String, Object?> json) => GuideScene(
        fromMs: (json['fromMs']! as num).toInt(),
        image: json['image']! as String,
        who: [...(json['who'] as List<Object?>? ?? const []).cast<String>()],
      );

  final int fromMs;

  /// File name in the `Book.scenes` folder beside the guide.
  final String image;

  /// Ids of the characters in it.
  final List<String> who;
}

class GuideCharacter {
  const GuideCharacter({
    required this.id,
    required this.states,
    this.avatar,
    this.image,
    this.names = const {},
  });

  factory GuideCharacter.fromJson(Map<String, Object?> json) {
    final avatar = json['avatar'] as String?;
    return GuideCharacter(
      id: json['id']! as String,
      avatar: avatar == null ? null : base64Decode(avatar),
      image: json['image'] as String?,
      names: {
        for (final MapEntry(:key, :value)
            in (json['names'] as Map<Object?, Object?>? ?? const {}).entries)
          key! as String: (value! as num).toInt(),
      },
      states: [
        for (final item in json['states']! as List<Object?>)
          GuideCharacterState.fromJson((item! as Map).cast<String, Object?>()),
      ]..sort((a, b) => a.fromMs.compareTo(b.fromMs)),
    );
  }

  final String id;
  final Uint8List? avatar;

  /// Large portrait: a file name, as in [GuideScene.image].
  final String? image;

  /// What the text calls them, and from when saying so gives nothing away.
  final Map<String, int> names;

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
    this.sameAs,
    this.dead = false,
  });

  factory GuideCharacterState.fromJson(Map<String, Object?> json) =>
      GuideCharacterState(
        fromMs: (json['fromMs']! as num).toInt(),
        name: json['name']! as String,
        role: json['role'] as String? ?? '',
        text: json['text']! as String,
        sameAs: json['sameAs'] as String?,
        dead: json['dead'] == true,
      );

  final int fromMs;
  final String name;
  final String role;
  final String text;

  /// Id of the character they turn out to be, from this state on.
  final String? sameAs;

  /// Whether the book has told their death.
  final bool dead;
}
