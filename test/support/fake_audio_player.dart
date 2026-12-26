import 'dart:async';

import 'package:just_audio/just_audio.dart';

/// An [AudioPlayer] without a platform, driven by the tests.
class FakeAudioPlayer extends AudioPlayer {
  final _playerState = StreamController<PlayerState>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration?>.broadcast();
  final _loopMode = StreamController<LoopMode>.broadcast();
  final _shuffle = StreamController<bool>.broadcast();
  final _currentIndex = StreamController<int?>.broadcast();
  final List<AudioSource> sources = [];

  bool isPlaying = false;
  bool shuffleEnabled = false;

  /// Mimics just_audio loading a lazily set queue from its first track.
  bool loadsFromStart = false;
  bool loaded = false;
  int? index;
  double currentVolume = 1;
  Duration currentPosition = Duration.zero;

  @override
  Stream<PlayerState> get playerStateStream => _playerState.stream;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<Duration?> get durationStream => _duration.stream;

  @override
  Stream<LoopMode> get loopModeStream => _loopMode.stream;

  @override
  Stream<bool> get shuffleModeEnabledStream => _shuffle.stream;

  @override
  Stream<int?> get currentIndexStream => _currentIndex.stream;

  @override
  bool get playing => isPlaying;

  @override
  Duration get position => currentPosition;

  Duration? currentDuration;

  @override
  Duration? get duration => currentDuration;

  @override
  double get volume => currentVolume;

  @override
  bool get shuffleModeEnabled => shuffleEnabled;

  @override
  LoopMode get loopMode => LoopMode.off;

  @override
  int? get currentIndex => index;

  @override
  Future<Duration?> setAudioSources(
    List<AudioSource> audioSources, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
    ShuffleOrder? shuffleOrder,
  }) async {
    sources
      ..clear()
      ..addAll(audioSources);
    index = initialIndex ?? (sources.isEmpty ? null : 0);
    currentPosition = initialPosition ?? Duration.zero;
    loaded = preload;
    _currentIndex.add(index);
    return null;
  }

  @override
  ProcessingState get processingState =>
      loaded ? ProcessingState.ready : ProcessingState.idle;

  @override
  Future<Duration?> load() async {
    _loadLazily();
    return currentDuration;
  }

  void _loadLazily() {
    if (loaded) return;
    loaded = true;
    if (!loadsFromStart) return;
    index = sources.isEmpty ? null : 0;
    currentPosition = Duration.zero;
    _currentIndex.add(index);
  }

  @override
  Future<void> insertAudioSource(int insertionIndex, AudioSource source) async {
    sources.insert(insertionIndex, source);
  }

  @override
  Future<void> addAudioSource(AudioSource source) async {
    sources.add(source);
  }

  @override
  Future<void> removeAudioSourceAt(int removedIndex) async {
    sources.removeAt(removedIndex);
    if (sources.isEmpty) {
      index = null;
    } else if (index != null) {
      if (removedIndex < index!) {
        index = index! - 1;
      } else if (removedIndex == index!) {
        index = removedIndex.clamp(0, sources.length - 1);
      }
    }
    _currentIndex.add(index);
  }

  @override
  Future<void> moveAudioSource(int oldIndex, int newIndex) async {
    final source = sources.removeAt(oldIndex);
    sources.insert(newIndex, source);
    if (index == oldIndex) {
      index = newIndex;
    } else if (index != null && oldIndex < index! && newIndex >= index!) {
      index = index! - 1;
    } else if (index != null && oldIndex > index! && newIndex <= index!) {
      index = index! + 1;
    }
    _currentIndex.add(index);
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    if (index != null) this.index = index;
    if (position != null) currentPosition = position;
    _currentIndex.add(this.index);
  }

  @override
  Future<void> setShuffleModeEnabled(bool enabled) async {
    shuffleEnabled = enabled;
    _shuffle.add(enabled);
  }

  @override
  Future<void> setVolume(double volume) async {
    currentVolume = volume;
  }

  @override
  Future<void> seekToNext() async => advance();

  /// Moves to the next source the way playback does at the end of a track.
  void advance() {
    index = index! + 1;
    _currentIndex.add(index);
  }

  void complete() {
    _playerState.add(PlayerState(true, ProcessingState.completed));
  }

  void emitPosition(Duration position) {
    currentPosition = position;
    _position.add(position);
  }

  @override
  Future<void> play() async {
    _loadLazily();
    isPlaying = true;
    _playerState.add(PlayerState(true, ProcessingState.ready));
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    _playerState.add(PlayerState(false, ProcessingState.ready));
  }

  @override
  Future<void> stop() async {
    isPlaying = false;
    _playerState.add(PlayerState(false, ProcessingState.idle));
  }

  @override
  Future<void> dispose() async {
    await Future.wait([
      _playerState.close(),
      _position.close(),
      _duration.close(),
      _loopMode.close(),
      _shuffle.close(),
      _currentIndex.close(),
    ]);
  }
}
