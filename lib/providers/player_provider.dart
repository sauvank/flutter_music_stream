import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/music_track.dart';
import '../services/audio_codec_support.dart';
import '../services/listening_log.dart';
import '../services/stream_relay.dart';

class PlayerProvider extends ChangeNotifier {
  PlayerProvider({
    this.onPositionChanged,
    this.onFadeDurationChanged,
    this.onVolumeChanged,
    this.onTrackListened,
    this.onCurrentTrackChanged,
    this.displayMetadata,
    this.onNowPlayingChanged,
    this.onQueueChanged,
    this.onAudiobookSpeedChanged,
    this.headersFor,
    this.isAvailable,
    this.relay,
    this.insistsOnPlaying = false,
    double audiobookSpeed = 1,
    Duration fadeDuration = const Duration(milliseconds: 500),
    double volume = 1,
    AudioPlayer? audioPlayer,
    ListeningLog? log,
    AudioCodecSupport codecSupport = const AudioCodecSupport(),
  })  : _codecSupport = codecSupport,
        _log = log ?? ListeningLog(),
        _fadeDuration = fadeDuration,
        _audiobookSpeed = audiobookSpeed,
        _volume = volume.clamp(0, 1),
        _player = audioPlayer ??
            AudioPlayer(
              // Android waits for 2.5 s of music by default, 5 s after a
              // cut, which a slow server turns into a long silence.
              audioLoadConfiguration: const AudioLoadConfiguration(
                androidLoadControl: AndroidLoadControl(
                  bufferForPlaybackDuration: Duration(milliseconds: 750),
                  bufferForPlaybackAfterRebufferDuration: Duration(seconds: 3),
                ),
              ),
            ) {
    unawaited(_player.setVolume(_volume));
    _subscriptions.add(_player.playerStateStream.listen((state) {
      notifyListeners();
      // Audiobooks are resumed days later, so pausing or finishing must not
      // wait for the next 5-second tick to remember the position.
      // Only a real pause counts: a queue restored at launch is idle at
      // 0:00 until it loads, and saving that would lose the bookmark.
      final paused = _wasPlaying && !state.playing;
      _wasPlaying = state.playing;
      // Play pressed outside the app (notification, headset, car).
      if (state.playing && _pendingRestore != null) {
        unawaited(_applyPendingRestore());
      }
      final track = _current;
      final completed = state.processingState == ProcessingState.completed;
      if (track != null && track.isAudiobook && completed) {
        _saveFinished(track);
      } else if (paused &&
          track != null &&
          track.isAudiobook &&
          _hasReachedBookmark(track, _player.position)) {
        _lastPersistedAt = DateTime.now();
        _log.heard(track.id, _lastPersistedAt);
        unawaited(onPositionChanged?.call(track.id, _player.position));
      }
    }));
    _subscriptions.add(_player.positionStream.listen((position) {
      final track = _current;
      _trackListening(track, position);
      // Sticky until the track changes: a first tick of the next track may
      // arrive before its index does.
      final duration = _player.duration;
      if (duration != null &&
          position >= duration - const Duration(seconds: 3)) {
        _reachedTrackEnd = true;
        _endedDuration = duration;
      }
      final now = DateTime.now();
      if (track != null &&
          _player.playing &&
          _player.processingState != ProcessingState.completed &&
          _hasReachedBookmark(track, position) &&
          now.difference(_lastPersistedAt) >= const Duration(seconds: 5)) {
        _lastPersistedAt = now;
        if (track.isAudiobook) _log.heard(track.id, now);
        _forgetSleep(track, position);
        unawaited(onPositionChanged?.call(track.id, position));
      }
      final sleepChapter = _sleepChapter;
      if (sleepChapter != null &&
          track != null &&
          track.chapterIndexAt(position.inMilliseconds) > sleepChapter) {
        unawaited(_sleep(fade: false));
      }
      _position.value = position;
    }));
    _subscriptions.add(_player.durationStream.listen((_) => notifyListeners()));
    _subscriptions.add(_player.loopModeStream.listen((_) => notifyListeners()));
    _subscriptions
        .add(_player.shuffleModeEnabledStream.listen((_) => notifyListeners()));
    relay?.fetcher.onRefused = _onRefused;
    _subscriptions.add(_player.currentIndexStream.listen((index) {
      // Loading a restored queue first reports index 0; ignore it so the
      // saved current track is not overwritten.
      final expected = _restoreIndex ?? _pendingRestore?.index;
      if (expected != null && index != expected) return;
      if (_wantedIndex != null && index != _wantedIndex) return;
      if (_sleepAtTrackEnd && _reachedTrackEnd) {
        _cancelSleepTimer();
        _markSlept(_endedDuration);
        unawaited(_pause().then((_) => _player.seek(Duration.zero)));
      }
      final previous = _current;
      final ended = _reachedTrackEnd;
      _reachedTrackEnd = false;
      _current = index != null && index < _queue.length ? _queue[index] : null;
      // A chapter that ran into the next one is finished too.
      if (ended &&
          previous != null &&
          previous.isAudiobook &&
          previous.id != _current?.id) {
        _saveFinished(previous);
      }
      _applySpeed();
      _resetListeningSession(_current);
      _announceTrack();
      notifyListeners();
      final track = _current;
      if (track != null && _player.playing) unawaited(_guardFormat(track));
    }));
  }

  /// Bookmarks [track] at its very end: the periodic save can be up to five
  /// seconds behind, which left finished books in progress. The tagged length
  /// may exceed the decoded one, so the longer of the two is kept.
  void _saveFinished(MusicTrack track) {
    final tagged = Duration(milliseconds: track.durationMs ?? 0);
    final end = _endedDuration > tagged ? _endedDuration : tagged;
    if (end == Duration.zero) return;
    _lastPersistedAt = DateTime.now();
    unawaited(onPositionChanged?.call(track.id, end));
  }

  static bool _isFlac(MusicTrack track) =>
      Uri.parse(track.uri).path.toLowerCase().endsWith('.flac');

  /// Pauses and reports [track] when this device has no decoder for it.
  /// Returns whether playback may go on.
  Future<bool> _guardFormat(MusicTrack track) async {
    if (!_isFlac(track) || await _codecSupport.canDecodeFlac()) return true;
    if (_isDisposed) return false;
    _fadeOperation++;
    await _pause();
    await _player.setVolume(_volume);
    unsupportedFormat.value = track;
    return false;
  }

  /// Credentials to stream a track that is not a local file.
  final Map<String, String> Function(Uri uri)? headersFor;

  /// Carries the streams of a player that cannot cope with refusals.
  final StreamRelay? relay;

  /// Whether the file of a track can still be reached.
  final Future<bool> Function(MusicTrack track)? isAvailable;

  /// just_audio_windows reports "paused" while it opens a file. When that
  /// lands during a call to play, just_audio takes it for a pause and never
  /// passes the call on: it has to be repeated.
  final bool insistsOnPlaying;
  int _playRequest = 0;

  /// The place in the queue asked for, until it plays: a Windows player
  /// refused a track falls back on another one.
  int? _wantedIndex;
  bool _starting = false;

  /// Set when a track could not be played because its file or server is out
  /// of reach, so the UI can say so.
  final ValueNotifier<MusicTrack?> unavailable = ValueNotifier(null);

  final AudioPlayer _player;
  final AudioCodecSupport _codecSupport;

  /// Set when the current track is in a format this device cannot decode, so
  /// the UI can explain the silence. Playback is paused instead of pretending.
  final ValueNotifier<MusicTrack?> unsupportedFormat = ValueNotifier(null);
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  final List<StreamSubscription<Object?>> _subscriptions = [];
  final Future<void> Function(String id, Duration position)? onPositionChanged;
  final Future<void> Function(Duration duration)? onFadeDurationChanged;
  final Future<void> Function(double volume)? onVolumeChanged;
  final Future<void> Function(String id)? onTrackListened;
  final Future<void> Function(MusicTrack track)? onCurrentTrackChanged;

  /// Translates stored tag placeholders for the system media notification.
  final String Function(String value)? displayMetadata;

  /// Called when the current track or the play/pause state changes, for
  /// surfaces outside the app such as the home screen widget.
  final void Function(MusicTrack? track, bool playing)? onNowPlayingChanged;
  String? _nowPlayingKey;

  /// Called when the queue or its current track changes, so the session
  /// can be restored on the next launch.
  final void Function(List<String> trackIds, String? currentId)? onQueueChanged;
  int _queueRevision = 0;
  int? _restoreIndex;

  /// Saved track and position of a queue restored at launch, until it is
  /// first played: the lazily loaded queue starts at its first track
  /// whatever index it was given.
  ({int index, Duration position})? _pendingRestore;

  /// The bookmark an audiobook is being opened at, until it plays from there.
  /// A long book takes seconds to open and reports 0:00 meanwhile: saving
  /// that would lose the bookmark, here and on the synced devices.
  ({String id, Duration position})? _opening;
  DateTime? _soughtBookmarkAt;

  void _openAt(MusicTrack track, Duration position) {
    _soughtBookmarkAt = null;
    _opening = track.isAudiobook && position > Duration.zero
        ? (id: track.id, position: position)
        : null;
  }

  /// Whether [position] is where [track] really is, and may be saved.
  bool _hasReachedBookmark(MusicTrack track, Duration position) {
    final opening = _opening;
    if (opening == null) return true;
    if (opening.id != track.id) {
      _opening = null;
      return true;
    }
    if (_player.processingState != ProcessingState.ready) return false;
    // A little before it: resuming may repeat the last words.
    if (position >= opening.position - const Duration(seconds: 10)) {
      _opening = null;
      return true;
    }
    final soughtAt = _soughtBookmarkAt;
    if (soughtAt == null) {
      if (!_player.playing) return false;
      _soughtBookmarkAt = DateTime.now();
      unawaited(_player.seek(opening.position));
    } else if (DateTime.now().difference(soughtAt) >
        const Duration(seconds: 30)) {
      // The file will not go there, and is being listened to all the same.
      _opening = null;
      return true;
    }
    return false;
  }

  final ListeningLog _log;

  /// Time since [track] was last heard, here or on a synced device.
  Duration _awayFrom(MusicTrack track) {
    final here = _log.heardAt(track.id);
    final any = track.lastPlayedAt;
    final last = here == null || any != null && any.isAfter(here) ? any : here;
    if (last == null) return Duration.zero;
    final away = DateTime.now().difference(last);
    return away.isNegative ? Duration.zero : away;
  }

  /// How much of a book to repeat after [away]: the longer the break, the
  /// more it takes to find the thread again.
  static Duration rewindAfter(Duration away) => Duration(
        seconds: away < const Duration(minutes: 5)
            ? 3
            : away < const Duration(hours: 3)
                ? 10
                : away < const Duration(days: 2)
                    ? 20
                    : 30,
      );

  /// Where to resume [track], paused at [position]: a little earlier, but
  /// never in the chapter before.
  ///
  /// [opening] it after a short break resumes exactly there.
  Duration _resumeFrom(
    MusicTrack track,
    Duration position, {
    bool opening = false,
  }) {
    if (opening && _awayFrom(track) < const Duration(minutes: 5)) {
      return position;
    }
    if (!track.isAudiobook || position <= const Duration(seconds: 3)) {
      return position;
    }
    final target = position - rewindAfter(_awayFrom(track));
    final chapter = track.chapterIndexAt(position.inMilliseconds);
    final start = chapter < 0
        ? Duration.zero
        : Duration(milliseconds: track.chapters[chapter].startMs);
    return target > start ? target : start;
  }

  /// Set by a jump made while paused: it plays from there exactly.
  bool _placed = false;

  /// The break a book was resumed after, and when.
  ({String id, Duration away, DateTime at})? _comeback;
  String? _comebackDismissed;
  static const _longBreak = Duration(days: 2);

  void _noteComeback(MusicTrack track) {
    final away = _awayFrom(track);
    if (!track.isAudiobook || away < _longBreak) return;
    _comebackDismissed = null;
    _comeback = (id: track.id, away: away, at: DateTime.now());
  }

  /// How long the current book had been left, when long enough to have
  /// forgotten it; null again after a few minutes of listening.
  Duration? get comeback {
    final track = _current;
    if (track == null || !track.isAudiobook || _comebackDismissed == track.id) {
      return null;
    }
    final resumed = _comeback;
    if (resumed != null && resumed.id == track.id) {
      return DateTime.now().difference(resumed.at) < const Duration(minutes: 10)
          ? resumed.away
          : null;
    }
    if (playing) return null;
    final away = _awayFrom(track);
    return away >= _longBreak ? away : null;
  }

  void dismissComeback() {
    _comebackDismissed = _current?.id;
    notifyListeners();
  }

  String? _queueKey;

  @override
  void notifyListeners() {
    super.notifyListeners();
    final queueCallback = onQueueChanged;
    final queueKey = '$_queueRevision|${_current?.id}';
    if (queueCallback != null && queueKey != _queueKey) {
      _queueKey = queueKey;
      queueCallback([for (final track in _queue) track.id], _current?.id);
    }
    final callback = onNowPlayingChanged;
    if (callback == null) return;
    final key = '${_current?.id}|${_player.playing}';
    if (key == _nowPlayingKey) return;
    _nowPlayingKey = key;
    callback(_current, _player.playing);
  }

  List<MusicTrack> _queue = [];
  MusicTrack? _current;
  Duration _fadeDuration;
  double _volume;
  int _fadeOperation = 0;
  int _changeRequest = 0;
  DateTime _lastPersistedAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? _listeningTrackId;
  Duration? _lastObservedPosition;
  Duration _listenedDuration = Duration.zero;
  bool _historyRecorded = false;
  String? _lastAnnouncedTrackId;
  bool _isDisposed = false;
  bool _reachedTrackEnd = false;
  Duration _endedDuration = Duration.zero;
  bool _wasPlaying = false;
  Timer? _sleepTimer;
  DateTime? _sleepAt;
  bool _sleepAtTrackEnd = false;

  /// Chapter after which an audiobook pauses, for "end of chapter".
  int? _sleepChapter;
  double _audiobookSpeed;
  final Future<void> Function(double speed)? onAudiobookSpeedChanged;

  MusicTrack? get current => _current;

  /// Speed applies to audiobooks only; music always plays at normal speed.
  double get speed => _current?.isAudiobook == true ? _audiobookSpeed : 1;

  void _applySpeed() {
    final target = speed;
    if (_player.speed != target) unawaited(_player.setSpeed(target));
  }

  /// Chapter of the current audiobook at [position], or -1 without chapters.
  int chapterIndexAt(Duration position) =>
      _current?.chapterIndexAt(position.inMilliseconds) ?? -1;

  Future<void> setSpeed(double speed) async {
    _audiobookSpeed = speed;
    _applySpeed();
    notifyListeners();
    await onAudiobookSpeedChanged?.call(speed);
  }

  /// Jumps by [offset] inside the current track, clamped to its bounds.
  Future<void> skipBy(Duration offset) async {
    // Relative to the restored bookmark, not to 0:00 of an unloaded queue.
    await _applyPendingRestore();
    final total = _player.duration;
    // Nor to the 0:00 of a book still opening at its bookmark.
    var target = (_opening?.position ?? _player.position) + offset;
    if (target < Duration.zero) target = Duration.zero;
    if (total != null && target > total) target = total;
    return seek(target);
  }

  /// Starts the chapter at [index] of the current track.
  Future<void> seekToChapter(int index) {
    final chapters = _current?.chapters ?? const <TrackChapter>[];
    if (index < 0 || index >= chapters.length) return Future.value();
    return seek(Duration(milliseconds: chapters[index].startMs));
  }

  /// Like a previous button: restarts the chapter after a few seconds,
  /// otherwise goes to the one before.
  Future<void> previousChapter() {
    final index = chapterIndexAt(_player.position);
    // Without chapter marks each file is a chapter: restart it, or go to
    // the previous file in its first seconds.
    if (index < 0) {
      return _player.position > const Duration(seconds: 3) || !hasPrevious
          ? seek(Duration.zero)
          : previous();
    }
    final start = Duration(milliseconds: _current!.chapters[index].startMs);
    if (_player.position - start > const Duration(seconds: 3) || index == 0) {
      return seek(start);
    }
    return seekToChapter(index - 1);
  }

  Future<void> nextChapter() {
    final index = chapterIndexAt(_player.position);
    if (index < 0) {
      return hasNext ? next() : skipBy(const Duration(seconds: 30));
    }
    if (index + 1 >= _current!.chapters.length) return next();
    return seekToChapter(index + 1);
  }

  bool get playing => _player.playing || _starting;

  /// Asked to play, but waiting for the file or the server.
  bool get loading =>
      _starting ||
      _player.playing &&
          (_player.processingState == ProcessingState.loading ||
              _player.processingState == ProcessingState.buffering);

  /// Android audio session of the player, which the visualizer attaches to.
  Stream<int?> get audioSessionIdStream =>
      _player.androidAudioSessionIdStream.distinct();
  Duration get position => _player.position;

  /// Position updates are published separately so that frequent ticks only
  /// rebuild progress widgets instead of every [PlayerProvider] listener.
  ValueListenable<Duration> get positionListenable => _position;
  Duration get duration => _player.duration ?? Duration.zero;
  bool get hasNext => _player.hasNext;
  bool get hasPrevious => _player.hasPrevious;
  bool get shuffleEnabled => _player.shuffleModeEnabled;
  LoopMode get loopMode => _player.loopMode;
  Duration get fadeDuration => _fadeDuration;
  double get volume => _volume;
  List<MusicTrack> get queue => List.unmodifiable(_queue);
  int? get currentIndex => _player.currentIndex;

  /// Whether the queue holds exactly the tracks [ids], in any order: an album
  /// or playlist is what plays only then, not when it shares one track.
  bool isPlayingFrom(Set<String> ids) =>
      ids.contains(_current?.id) &&
      _queue.length == ids.length &&
      _queue.every((track) => ids.contains(track.id));

  /// When the sleep timer pauses playback, or null without a timed sleep.
  DateTime? get sleepAt => _sleepAt;
  bool get sleepAtTrackEnd => _sleepAtTrackEnd;
  bool get sleepAtChapterEnd => _sleepChapter != null;
  bool get sleepTimerActive =>
      _sleepAt != null || _sleepAtTrackEnd || _sleepChapter != null;

  /// Pauses when the current audiobook chapter ends.
  void setSleepAtChapterEnd() {
    final index = chapterIndexAt(_player.position);
    _cancelSleepTimer();
    if (index >= 0) _sleepChapter = index;
    _markSleepStart();
    notifyListeners();
  }

  /// Pauses with a long fade after [delay]; null cancels the sleep timer.
  void setSleepTimer(Duration? delay) {
    _cancelSleepTimer();
    _log.sleep = null;
    if (delay != null) {
      _markSleepStart();
      _sleepAt = DateTime.now().add(delay);
      _sleepTimer = Timer(delay, () => unawaited(_sleep()));
    }
    notifyListeners();
  }

  /// Pauses when the current track ends on its own, not on a manual skip.
  void setSleepAtTrackEnd() {
    _cancelSleepTimer();
    _sleepAtTrackEnd = true;
    _markSleepStart();
    notifyListeners();
  }

  void _markSleepStart() {
    final track = _current;
    _log.sleep = track == null || !track.isAudiobook
        ? null
        : SleepStart(
            trackId: track.id,
            // A book restored or opening still reports 0:00.
            position: _pendingRestore?.position ??
                _opening?.position ??
                _player.position,
          );
  }

  /// The timer paused the book at [position].
  void _markSlept(Duration position) {
    final start = _log.sleep;
    if (start == null) return;
    _log.sleep = SleepStart(
      trackId: start.trackId,
      position: start.position,
      pausedAt: position,
    );
  }

  /// Once listening has gone on for a while, nobody wants to go back.
  void _forgetSleep(MusicTrack track, Duration position) {
    final paused = _log.sleep?.pausedAt;
    if (paused == null) return;
    if (_log.sleep!.trackId != track.id ||
        position > paused + const Duration(minutes: 10)) {
      _log.sleep = null;
    }
  }

  /// Where the sleep timer was started, once it has paused the book.
  ({MusicTrack track, Duration position})? get sleepReturn {
    final start = _log.sleep;
    if (start == null || start.pausedAt == null) return null;
    final track = _queue.where((item) => item.id == start.trackId).firstOrNull;
    return track == null ? null : (track: track, position: start.position);
  }

  void dismissSleepReturn() {
    _log.sleep = null;
    notifyListeners();
  }

  /// Plays again from where the sleep timer was started.
  Future<void> returnFromSleep() async {
    final target = sleepReturn;
    if (target == null) return;
    final index = _queue.indexOf(target.track);
    dismissSleepReturn();
    if (_pendingRestore != null) {
      _current = target.track;
      _pendingRestore = (index: index, position: target.position);
      if (!await _reach(target.track, _applyPendingRestore)) return;
    } else if (target.track.id == _current?.id) {
      await seek(target.position);
    } else {
      _wantedIndex = null;
      relay?.fetcher.release();
      await _player.seek(target.position, index: index);
      _current = target.track;
      _announceTrack();
    }
    _placed = false;
    notifyListeners();
    if (!_player.playing) await _playWithFade();
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepAt = null;
    _sleepAtTrackEnd = false;
    _sleepChapter = null;
  }

  Future<void> _sleep({bool fade = true}) async {
    _cancelSleepTimer();
    notifyListeners();
    if (!_player.playing) {
      // Paused by hand before: nobody fell asleep.
      _log.sleep = null;
      return;
    }
    if (!fade) {
      _markSlept(_player.position);
      await _pause();
      return;
    }
    if (await _fadeTo(0, duration: const Duration(seconds: 8))) {
      _markSlept(_player.position);
      await _pause();
      await _player.setVolume(_volume);
    }
  }

  /// Loads a saved queue paused, ready to resume where it stopped.
  Future<void> restoreQueue(List<MusicTrack> tracks, String? currentId) async {
    if (tracks.isEmpty || _queue.isNotEmpty) return;
    final index =
        tracks.indexWhere((track) => track.id == currentId).clamp(0, 1 << 30);
    final track = tracks[index];
    _queue = List.of(tracks);
    _queueRevision++;
    _current = track;
    _resetListeningSession(track, force: true);
    _restoreIndex = index;
    try {
      final position = Duration(milliseconds: track.lastPositionMs);
      await _player.setAudioSources(
        tracks.map(_audioSource).toList(),
        initialIndex: index,
        initialPosition: position,
        preload: false,
      );
      if (_player.currentIndex != index) {
        await _player.seek(position, index: index);
      }
      _pendingRestore = (index: index, position: position);
      // Even for a bookmark far into a book: opening it reads its start and
      // its index first.
      prepare([track]);
    } finally {
      _restoreIndex = null;
    }
    _applySpeed();
    notifyListeners();
  }

  /// Reloads a restored queue that has not played yet when its tracks have
  /// moved, from a lost copy to the server for one.
  void relocateRestored(MusicTrack? Function(String id) find) {
    if (_pendingRestore == null || _starting || _player.playing) return;
    final tracks = [for (final track in _queue) find(track.id) ?? track];
    final moved = [
      for (var i = 0; i < tracks.length; i++)
        if (tracks[i].uri != _queue[i].uri) i,
    ].isNotEmpty;
    if (!moved) return;
    final id = _current?.id;
    _pendingRestore = null;
    _queue = [];
    unawaited(restoreQueue(tracks, id).catchError((Object error) {
      debugPrint('Queue relocation failed: ${error.runtimeType}');
    }));
  }

  /// Lands a restored queue on its saved track and position before anything
  /// plays or moves; afterwards the player behaves as for any other queue.
  Future<void> _applyPendingRestore() async {
    final pending = _pendingRestore;
    if (pending == null) return;
    _pendingRestore = null;
    if (_current case final track?) {
      _want(track, pending.index);
      _openAt(track, pending.position);
    }
    _restoreIndex = pending.index;
    try {
      if (_player.processingState == ProcessingState.idle) {
        await _player.load();
      }
      await _player.seek(pending.position, index: pending.index);
    } finally {
      _restoreIndex = null;
    }
  }

  /// Where [track] starts when opened. Only audiobooks resume: a song
  /// reopened at its saved position could start seconds before its end and
  /// give way to the next track.
  Duration _openingPosition(MusicTrack track) {
    if (!track.isAudiobook) return Duration.zero;
    final total = track.durationMs;
    // Only a genuinely completed book starts over. Treating the last
    // 30 seconds as finished made a tap in the audiobook list discard a
    // valid bookmark, unlike resuming from the mini player.
    if (total != null && total > 1000 && track.lastPositionMs >= total - 1000) {
      return Duration.zero;
    }
    return _resumeFrom(track, Duration(milliseconds: track.lastPositionMs),
        opening: true);
  }

  Future<void> playTrack(MusicTrack track, List<MusicTrack> library) async {
    _pendingRestore = null;
    // An audiobook never runs on into music, only into the next chapters of
    // the same book (same album and author) when they are queued with it.
    if (track.isAudiobook) {
      final start = track;
      library = track.album == MusicTrack.unknownAlbum
          ? [track]
          : [
              for (final item in library)
                if (item.id == start.id)
                  start
                else if (item.isAudiobook &&
                    item.album == start.album &&
                    item.artist == start.artist)
                  item,
            ];
      if (!library.any((item) => item.id == track.id)) library = [track];
      // Chapters are read in order.
      if (library.length > 1 && _player.shuffleModeEnabled) {
        await _player.setShuffleModeEnabled(false);
      }
    }
    final startIndex = library.indexWhere((item) => item.id == track.id);
    final queue = library;
    final position = _openingPosition(track);
    _noteComeback(track);
    _placed = false;
    // The server may take seconds: the track shows up at once.
    var request = _playRequest;
    if (isAvailable != null && await isAvailable!(track)) {
      request = ++_playRequest;
      _current = track;
      _starting = true;
      notifyListeners();
    }
    final ready = await _reach(track, () {
      _queue = List.of(queue);
      _queueRevision++;
      final sources = queue.map(_audioSource).toList();
      _want(track, startIndex < 0 ? 0 : startIndex);
      _openAt(track, position);
      return _player.setAudioSources(
        sources,
        initialIndex: startIndex < 0 ? 0 : startIndex,
        initialPosition: position,
        preload: true,
      );
    });
    // Paused, or another track chosen, while the server was answering.
    if (!ready || request != _playRequest) return;
    _current = track;
    _applySpeed();
    _resetListeningSession(track, force: true);
    _announceTrack();
    await _playWithFade();
  }

  Future<void> playAll(List<MusicTrack> tracks) async {
    if (tracks.isEmpty) return;
    if (_player.loopMode == LoopMode.one) {
      await _player.setLoopMode(LoopMode.off);
    }
    await playTrack(tracks.first, tracks);
  }

  /// Plays a shuffled copy so the visible queue matches the listening order.
  Future<void> playShuffled(List<MusicTrack> tracks, {Random? random}) async {
    if (tracks.isEmpty) return;
    if (_player.shuffleModeEnabled) {
      await _player.setShuffleModeEnabled(false);
    }
    await playAll(List.of(tracks)..shuffle(random));
  }

  /// Inserts [tracks] after the current one, preserving their order.
  Future<void> playNextAll(List<MusicTrack> tracks) async {
    if (tracks.isEmpty) return;
    if (_queue.isEmpty || _player.currentIndex == null) {
      await playAll(tracks);
      return;
    }
    for (final track in tracks.reversed) {
      await playNext(track);
    }
  }

  Future<void> addAllToQueue(List<MusicTrack> tracks) async {
    if (tracks.isEmpty) return;
    if (_queue.isEmpty) {
      await playAll(tracks);
      return;
    }
    for (final track in tracks) {
      await addToQueue(track);
    }
  }

  Future<void> playRemote(
    MusicTrack track, {
    Map<String, String> headers = const {},
  }) =>
      playRemoteQueue([track], headers: headers);

  /// Streams a server folder as one queue. Tracks already imported may be
  /// passed as local `file:` tracks; authorization headers are only sent to
  /// remote sources.
  Future<void> playRemoteQueue(
    List<MusicTrack> tracks, {
    int startIndex = 0,
    Map<String, String> headers = const {},
  }) async {
    _pendingRestore = null;
    if (tracks.isEmpty) return;
    final index = startIndex.clamp(0, tracks.length - 1);
    _queue = List.of(tracks);
    _queueRevision++;
    _current = _queue[index];
    _resetListeningSession(_current, force: true);
    _announceTrack();
    final ready = await _start(() => _player.setAudioSources(
          [
            for (final track in _queue)
              _audioSource(
                track,
                headers:
                    Uri.parse(track.uri).isScheme('file') ? const {} : headers,
              ),
          ],
          initialIndex: index,
          initialPosition: _openingPosition(_queue[index]),
        ));
    if (ready) await _playWithFade();
  }

  Future<void> playAt(int index) async {
    if (index < 0 || index >= _queue.length) return;
    await _applyPendingRestore();
    final wasPlaying = _player.playing;
    if (wasPlaying && !await _fadeTo(0)) return;
    _wantedIndex = null;
    relay?.fetcher.release();
    Future<void> move() => _player.seek(Duration.zero, index: index);
    final ready = wasPlaying || await _start(move);
    if (wasPlaying) await move();
    _current = _queue[index];
    _announceTrack();
    notifyListeners();
    if (wasPlaying) {
      await _fadeTo(_volume);
    } else if (ready) {
      await _playWithFade();
    }
  }

  Future<void> playNext(MusicTrack track) async {
    final index = _player.currentIndex;
    if (_queue.isEmpty || index == null) {
      await playTrack(track, [track]);
      return;
    }
    if (_player.shuffleModeEnabled) {
      await _player.setShuffleModeEnabled(false);
    }
    final insertionIndex = (index + 1).clamp(0, _queue.length);
    await _player.insertAudioSource(insertionIndex, _audioSource(track));
    _queue.insert(insertionIndex, track);
    _queueRevision++;
    notifyListeners();
  }

  Future<void> addToQueue(MusicTrack track) async {
    if (_queue.isEmpty) {
      await playTrack(track, [track]);
      return;
    }
    await _player.addAudioSource(_audioSource(track));
    _queue.add(track);
    _queueRevision++;
    notifyListeners();
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    final removed = _queue.removeAt(index);
    _queueRevision++;
    if (_queue.isEmpty) _current = null;
    notifyListeners();
    try {
      await _player.removeAudioSourceAt(index);
    } catch (_) {
      _queue.insert(index, removed);
      _queueRevision++;
      _syncCurrentTrack();
      notifyListeners();
      rethrow;
    }
    _syncCurrentTrack();
    notifyListeners();
  }

  Future<void> removeTracksByIds(Set<String> ids) async {
    if (ids.isEmpty || !_queue.any((track) => ids.contains(track.id))) return;
    _fadeOperation++;
    if (_current != null && ids.contains(_current!.id)) {
      await _pause();
    }
    for (var index = _queue.length - 1; index >= 0; index--) {
      if (ids.contains(_queue[index].id)) await removeFromQueue(index);
    }
    if (_queue.isEmpty) await _player.stop();
  }

  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    if (newIndex < 0 || newIndex >= _queue.length || oldIndex == newIndex) {
      return;
    }
    final track = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, track);
    _queueRevision++;
    notifyListeners();
    try {
      await _player.moveAudioSource(oldIndex, newIndex);
    } catch (_) {
      _queue.removeAt(newIndex);
      _queue.insert(oldIndex, track);
      _queueRevision++;
      _syncCurrentTrack();
      notifyListeners();
      rethrow;
    }
    _syncCurrentTrack();
    notifyListeners();
  }

  Future<void> toggle() async {
    if (_starting) {
      await _pause();
      return;
    }
    final track = _current;
    if (_pendingRestore case final pending? when track != null) {
      _pendingRestore = (
        index: pending.index,
        position: _resumeFrom(track, pending.position, opening: true),
      );
      _noteComeback(track);
      _placed = true;
      // The server may take seconds: the button answers at once.
      final request = ++_playRequest;
      _setStarting(true);
      if (!await _reach(track, _applyPendingRestore)) return;
      // Paused, or another track chosen, while the server was answering.
      if (request != _playRequest) return;
    }
    if (_player.playing) {
      if (await _fadeTo(0)) {
        await _pause();
        await _player.setVolume(_volume);
      }
      return;
    }
    // Picking a book back up repeats the last words before the pause.
    // Only once loaded: before that the player may report 0:00.
    if (track != null &&
        track.isAudiobook &&
        !_placed &&
        _player.processingState == ProcessingState.ready) {
      _noteComeback(track);
      final from = _resumeFrom(track, _player.position);
      if (from != _player.position) await _player.seek(from);
    }
    _placed = false;
    await _playWithFade();
  }

  Future<void> setFadeDuration(Duration duration) async {
    if (_fadeDuration == duration) return;
    _fadeDuration = duration;
    _fadeOperation++;
    await _player.setVolume(_volume);
    notifyListeners();
    await onFadeDurationChanged?.call(duration);
  }

  Future<void> setVolume(double volume) async {
    final normalized = volume.clamp(0, 1).toDouble();
    if (_volume == normalized) return;
    _volume = normalized;
    _fadeOperation++;
    await _player.setVolume(normalized);
    notifyListeners();
    await onVolumeChanged?.call(normalized);
  }

  Future<void> toggleShuffle() async {
    final enabled = !_player.shuffleModeEnabled;
    if (enabled) await _player.shuffle();
    await _player.setShuffleModeEnabled(enabled);
  }

  Future<void> cycleLoopMode() =>
      _player.setLoopMode(switch (_player.loopMode) {
        LoopMode.off => LoopMode.all,
        LoopMode.all => LoopMode.one,
        LoopMode.one => LoopMode.off,
      });

  Future<void> seek(Duration position) async {
    await _applyPendingRestore();
    _opening = null;
    _reachedTrackEnd = false;
    _placed = !_player.playing;
    // Jumping elsewhere moves "end of chapter" to the chapter landed in.
    if (_sleepChapter != null) {
      final index = chapterIndexAt(position);
      if (index >= 0) _sleepChapter = index;
    }
    // An explicit jump is a new bookmark, even while paused.
    final track = _current;
    if (track != null && track.isAudiobook) {
      _lastPersistedAt = DateTime.now();
      unawaited(onPositionChanged?.call(track.id, position));
    }
    return _player.seek(position);
  }

  Future<void> next() => _changeTrack(_player.seekToNext);
  Future<void> previous() => _changeTrack(_player.seekToPrevious);

  void _want(MusicTrack track, int index) {
    final relay = this.relay;
    if (relay == null || !track.isStream) return;
    _wantedIndex = index;
    relay.fetcher.prioritize(Uri.parse(track.uri));
  }

  /// Has the start of [tracks] fetched, for them to play at once.
  void prepare(Iterable<MusicTrack> tracks) {
    relay?.fetcher.prepare([
      for (final track in tracks)
        if (track.isStream) Uri.parse(track.uri),
    ]);
  }

  /// Prepares the next tracks in listening order.
  void _prepareUpcoming() {
    if (relay == null || _queue.isEmpty) return;
    final order = _player.effectiveIndices;
    final at = order.indexOf(_player.currentIndex ?? -1);
    if (at < 0) return;
    prepare([
      for (final index in order.skip(at + 1).take(3))
        if (index < _queue.length) _queue[index],
    ]);
  }

  void _onRefused(Uri uri) {
    final track = _current;
    if (_isDisposed || track == null || track.uri != uri.toString()) return;
    if (!loading) return;
    unavailable.value = null;
    unavailable.value = track;
    unawaited(_pause());
  }

  Future<void> _pause() {
    _wantedIndex = null;
    relay?.fetcher.release();
    _playRequest++;
    _setStarting(false);
    return _player.pause();
  }

  void _setStarting(bool value) {
    if (_starting == value) return;
    _starting = value;
    notifyListeners();
  }

  void _play() {
    final request = ++_playRequest;
    unawaited(_player.play());
    if (insistsOnPlaying) {
      unawaited(_insist(request));
    } else {
      // From here the player itself tells whether it is loading.
      _setStarting(false);
    }
  }

  /// Runs [load] while showing that playback was asked for. False when it was
  /// paused, or something else chosen, meanwhile.
  Future<bool> _start(Future<void> Function() load) async {
    final request = ++_playRequest;
    _setStarting(true);
    try {
      await load();
    } catch (_) {
      if (request == _playRequest) _setStarting(false);
      rethrow;
    }
    return request == _playRequest;
  }

  /// Repeats a play call until the position moves, or gives up after a time
  /// no server should take.
  Future<void> _insist(int request) async {
    _setStarting(true);
    final from = _player.position;
    final track = _current;
    for (var attempt = 0; attempt < 120; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (_isDisposed || request != _playRequest) return;
      final wanted = _wantedIndex;
      if (wanted != null && _player.currentIndex != wanted) {
        // Every two seconds, the time for the player to follow.
        if (attempt % 8 == 0) unawaited(_player.seek(null, index: wanted));
        continue;
      }
      if (_player.playing && _player.position != from) {
        _wantedIndex = null;
        relay?.fetcher.release();
        _setStarting(false);
        return;
      }
      if (!_player.playing) unawaited(_player.play());
    }
    _setStarting(false);
    unavailable.value = track;
    await _pause();
  }

  /// Runs [load], reporting [track] when neither its file nor its server
  /// answers.
  Future<bool> _reach(MusicTrack track, Future<void> Function() load) async {
    final isAvailable = this.isAvailable;
    if (isAvailable == null) {
      await load();
      return true;
    }
    unavailable.value = null;
    if (await isAvailable(track)) {
      try {
        await load();
        return true;
      } on PlayerInterruptedException {
        // Another track was chosen meanwhile.
        return false;
      } catch (error) {
        debugPrint('Playback failed: ${error.runtimeType}');
      }
    }
    _setStarting(false);
    unavailable.value = track;
    return false;
  }

  Future<void> _playWithFade() async {
    final track = _current;
    if (track != null && !await _guardFormat(track)) {
      _setStarting(false);
      return;
    }
    _fadeOperation++;
    if (_fadeDuration == Duration.zero) {
      await _player.setVolume(_volume);
      _play();
      return;
    }
    await _player.setVolume(0);
    _play();
    await _fadeTo(_volume);
  }

  Future<void> _changeTrack(Future<void> Function() change) async {
    final request = ++_changeRequest;
    await _applyPendingRestore();
    _wantedIndex = null;
    relay?.fetcher.release();
    final wasPlaying = _player.playing;
    if (wasPlaying && !await _fadeTo(0)) {
      // A second quick press took over the fade: both skips count, and the
      // later one restores the volume.
      if (request != _changeRequest) await change();
      return;
    }
    await change();
    if (wasPlaying) await _fadeTo(_volume);
  }

  Future<bool> _fadeTo(double target, {Duration? duration}) async {
    final fadeDuration = duration ?? _fadeDuration;
    final operation = ++_fadeOperation;
    if (fadeDuration == Duration.zero) {
      await _player.setVolume(target);
      return operation == _fadeOperation;
    }

    final start = _player.volume;
    final steps = (fadeDuration.inMilliseconds / 50).ceil().clamp(1, 200);
    final delay = Duration(
      microseconds: (fadeDuration.inMicroseconds / steps).round(),
    );
    for (var step = 1; step <= steps; step++) {
      await Future<void>.delayed(delay);
      if (operation != _fadeOperation) return false;
      final progress = step / steps;
      await _player.setVolume(start + (target - start) * progress);
    }
    return operation == _fadeOperation;
  }

  AudioSource _audioSource(
    MusicTrack track, {
    Map<String, String> headers = const {},
  }) =>
      AudioSource.uri(
        relay?.addressOf(Uri.parse(track.uri)) ?? Uri.parse(track.uri),
        // The relay adds them itself.
        headers: relay != null
            ? const {}
            : headers.isNotEmpty || track.uri.startsWith('file:')
                ? headers
                : headersFor?.call(Uri.parse(track.uri)) ?? const {},
        tag: MediaItem(
          id: track.id,
          title: track.title,
          artist: displayMetadata?.call(track.artist) ?? track.artist,
          album: displayMetadata?.call(track.album) ?? track.album,
          duration: track.durationMs == null
              ? null
              : Duration(milliseconds: track.durationMs!),
          artUri:
              track.artworkUri == null ? null : Uri.parse(track.artworkUri!),
        ),
      );

  void _syncCurrentTrack() {
    final index = _player.currentIndex;
    _current = index != null && index < _queue.length ? _queue[index] : null;
    _applySpeed();
    _announceTrack();
  }

  void _announceTrack() {
    final track = _current;
    if (track == null) {
      _lastAnnouncedTrackId = null;
      return;
    }
    if (_lastAnnouncedTrackId == track.id) return;
    _lastAnnouncedTrackId = track.id;
    _prepareUpcoming();
    unawaited(Future<void>.delayed(const Duration(milliseconds: 400), () async {
      if (!_isDisposed && _current?.id == track.id) {
        await onCurrentTrackChanged?.call(track);
      }
    }));
  }

  void _resetListeningSession(MusicTrack? track, {bool force = false}) {
    if (!force && track?.id == _listeningTrackId) return;
    _listeningTrackId = track?.id;
    _lastObservedPosition = null;
    _listenedDuration = Duration.zero;
    _historyRecorded = false;
  }

  void _trackListening(MusicTrack? track, Duration position) {
    if (track == null) return;
    if (track.id != _listeningTrackId) _resetListeningSession(track);
    final previous = _lastObservedPosition;
    _lastObservedPosition = position;
    if (!_player.playing || _historyRecorded || previous == null) return;

    final progress = position - previous;
    if (progress <= Duration.zero || progress > const Duration(seconds: 2)) {
      return;
    }
    _listenedDuration += progress;
    final knownDuration = _player.duration ??
        (track.durationMs == null
            ? null
            : Duration(milliseconds: track.durationMs!));
    final halfDuration = knownDuration != null && knownDuration > Duration.zero
        ? Duration(
            microseconds: (knownDuration.inMicroseconds / 2).round(),
          )
        : const Duration(seconds: 30);
    final required = halfDuration < const Duration(seconds: 30)
        ? halfDuration
        : const Duration(seconds: 30);
    if (_listenedDuration < required) return;
    _historyRecorded = true;
    unawaited(onTrackListened?.call(track.id));
  }

  @override
  void dispose() {
    _isDisposed = true;
    _fadeOperation++;
    _sleepTimer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_player.dispose());
    _position.dispose();
    unsupportedFormat.dispose();
    unavailable.dispose();
    super.dispose();
  }
}
