import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Tells Windows which track is playing: volume panel, lock screen and any
/// program that reads it. Handled by `third_party/just_audio_windows`.
class WindowsNowPlayingService {
  const WindowsNowPlayingService({@visibleForTesting this.enabled});

  final bool? enabled;

  static const _channel = MethodChannel('com.ryanheise.just_audio.methods');

  Future<void> update({
    required String? title,
    required String? artist,
    required String? album,
    required String? artworkUri,
  }) async {
    if (!(enabled ?? Platform.isWindows)) return;
    final artwork = Uri.tryParse(artworkUri ?? '');
    try {
      await _channel.invokeMethod<void>('setNowPlaying', {
        'title': title ?? '',
        'artist': artist ?? '',
        'album': album ?? '',
        'artworkPath': artwork?.scheme == 'file' ? artwork!.toFilePath() : null,
      });
    } on PlatformException catch (error) {
      debugPrint('Now playing update failed: ${error.code}');
    } on MissingPluginException {
      // Player module unavailable (tests).
    }
  }
}
