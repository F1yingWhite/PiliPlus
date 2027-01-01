import 'dart:async' show StreamSubscription;

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart';

/// HarmonyOS (OHOS) Picture-in-Picture bridge for `BiliPipPlugin`
/// (`com.piliplus.harmony/pip`).
abstract final class OhosPipHelper {
  static const MethodChannel _channel = MethodChannel(
    'com.piliplus.harmony/pip',
  );
  static const EventChannel _events = EventChannel(
    'com.piliplus.harmony/pip/events',
  );

  static bool _initialized = false;
  static bool _available = false;
  static bool _active = false;
  static StreamSubscription<dynamic>? _eventSub;

  static bool get isAvailable => _available;
  static bool get isActive => _active;

  static Future<void> init() async {
    if (!PlatformUtils.isOhos || _initialized) return;
    try {
      _available = await _channel.invokeMethod<bool>('isSupported') ?? false;
      _initialized = true;
    } on MissingPluginException {
      _available = false;
      return;
    } catch (_) {
      _available = false;
      _initialized = true;
    }
    if (!_available || _eventSub != null) return;
    try {
      _eventSub = _events.receiveBroadcastStream().listen(
        (dynamic event) {
          if (event is Map && event['event'] == 'closed') {
            _active = false;
          }
        },
        onError: (_) {
          _eventSub = null;
        },
        onDone: () {
          _eventSub = null;
        },
        cancelOnError: true,
      );
    } catch (_) {
      _eventSub = null;
    }
  }

  static Future<bool> enter({
    int? width,
    int? height,
    bool autoEnter = false,
    bool isLive = false,
    bool isPlaying = false,
  }) async {
    if (!PlatformUtils.isOhos || !_available) return false;
    try {
      final ok =
          await _channel.invokeMethod<bool>('enterPip', <String, Object>{
            'width': width ?? 0,
            'height': height ?? 0,
            'autoEnter': autoEnter,
            'isLive': isLive,
            'isPlaying': isPlaying,
          }) ??
          false;
      if (ok && !autoEnter) {
        _active = true;
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  static Future<void> updateState({
    required bool isPlaying,
    required bool isLive,
  }) async {
    if (!PlatformUtils.isOhos || !_available) return;
    try {
      await _channel.invokeMethod<void>('updatePipState', <String, Object>{
        'isPlaying': isPlaying,
        'isLive': isLive,
      });
    } catch (_) {}
  }

  static Future<void> stop() async {
    _active = false;
    if (!PlatformUtils.isOhos || !_available) return;
    try {
      await _channel.invokeMethod<void>('stopPip');
    } catch (_) {}
  }

  static Future<void> dispose() async {
    _initialized = false;
    _available = false;
    _active = false;
    await _eventSub?.cancel();
    _eventSub = null;
  }
}
