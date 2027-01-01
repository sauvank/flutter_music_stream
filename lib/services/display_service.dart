import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The screen itself: taken over whole, and kept lit.
class DisplayService {
  const DisplayService._();

  static const _channel = MethodChannel('com.sauvank.musicstream/display');

  /// [fullScreen] hides the bars of the system, or of the window; [awake]
  /// keeps the screen from turning off. Only a comfort: failing is harmless.
  static Future<void> set({
    required bool fullScreen,
    required bool awake,
  }) async {
    await _try(() => _channel
        .invokeMethod<void>('set', {'fullScreen': fullScreen, 'awake': awake}));
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      await _try(() => SystemChrome.setEnabledSystemUIMode(
            fullScreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
          ));
    }
  }

  static Future<void> _try(Future<void> Function() change) async {
    try {
      await change();
    } on MissingPluginException {
      // Not on this system.
    } on PlatformException catch (error) {
      debugPrint('Display not changed: ${error.code}');
    }
  }
}
