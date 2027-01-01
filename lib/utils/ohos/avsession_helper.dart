import 'dart:async' show StreamSubscription, Timer;

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart';

/// HarmonyOS (OHOS) AVSession + BackgroundTasksKit bridge for
/// `BiliAvSessionPlugin` (`com.piliplus.harmony/avsession`).
abstract final class OhosAvSessionHelper {
  static const MethodChannel _channel = MethodChannel(
    'com.piliplus.harmony/avsession',
  );
  static const EventChannel _events = EventChannel(
    'com.piliplus.harmony/avsession/events',
  );

  static const int _maxCommandRetryAttempts = 3;
  static const int _initialCommandRetryDelayMs = 250;

  static StreamSubscription<dynamic>? _commandSub;
  static Timer? _commandRetryTimer;
  static int _commandRetryAttempts = 0;
  static void Function(String command, {int? positionMs, int? deltaMs})?
  _onCommand;

  static void _scheduleCommandRetry() {
    if (_commandRetryTimer != null || _onCommand == null) return;
    if (_commandRetryAttempts >= _maxCommandRetryAttempts) return;
    final delayMs = _initialCommandRetryDelayMs << _commandRetryAttempts;
    _commandRetryAttempts++;
    _commandRetryTimer = Timer(Duration(milliseconds: delayMs), () {
      _commandRetryTimer = null;
      if (_onCommand == null) return;
      _subscribeCommands();
    });
  }

  static void _subscribeCommands() {
    if (_commandSub != null || _onCommand == null) return;
    _commandRetryTimer?.cancel();
    _commandRetryTimer = null;
    try {
      _commandSub = _events.receiveBroadcastStream().listen(
        (dynamic event) {
          if (event is Map) {
            final command = event['command'];
            if (command is String) {
              _commandRetryAttempts = 0;
              _onCommand?.call(
                command,
                positionMs: (event['positionMs'] as num?)?.toInt(),
                deltaMs: (event['deltaMs'] as num?)?.toInt(),
              );
            }
          }
        },
        onError: (Object error) {
          _commandSub = null;
          if (error is! MissingPluginException) {
            _scheduleCommandRetry();
          }
        },
        onDone: () {
          _commandSub = null;
          _scheduleCommandRetry();
        },
        cancelOnError: true,
      );
    } catch (error) {
      _commandSub = null;
      if (error is! MissingPluginException) {
        _scheduleCommandRetry();
      }
    }
  }

  static void listenCommands(
    void Function(String command, {int? positionMs, int? deltaMs}) onCommand,
  ) {
    if (!PlatformUtils.isOhos) return;
    _onCommand = onCommand;
    if (_commandSub != null) return;
    _commandRetryTimer?.cancel();
    _commandRetryTimer = null;
    _commandRetryAttempts = 0;
    _subscribeCommands();
  }

  static Future<void> cancelCommands() async {
    _onCommand = null;
    _commandRetryTimer?.cancel();
    _commandRetryTimer = null;
    _commandRetryAttempts = 0;
    await _commandSub?.cancel();
    _commandSub = null;
  }

  static Future<bool> updateSession({
    required String assetId,
    required String title,
    String artist = '',
    String mediaImage = '',
    int durationMs = 0,
    int positionMs = 0,
    double speed = 1.0,
    required bool playing,
    bool buffering = false,
    bool completed = false,
    bool isLive = false,
    bool canSkipNext = false,
    bool canSkipPrev = false,
    bool keepBackground = false,
  }) async {
    if (!PlatformUtils.isOhos) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'updateSession',
        <String, Object>{
          'assetId': assetId,
          'title': title,
          'artist': artist,
          'mediaImage': mediaImage,
          'durationMs': durationMs,
          'positionMs': positionMs,
          'speed': speed,
          'playing': playing,
          'buffering': buffering,
          'completed': completed,
          'isLive': isLive,
          'canSkipNext': canSkipNext,
          'canSkipPrev': canSkipPrev,
          'keepBackground': keepBackground,
        },
      );
      if (_onCommand != null &&
          _commandSub == null &&
          _commandRetryTimer == null) {
        _commandRetryAttempts = 0;
        _subscribeCommands();
      }
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> setBackgroundAudio(bool enabled) async {
    if (!PlatformUtils.isOhos) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'setBackgroundAudio',
        <String, Object>{'enabled': enabled},
      );
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> release() async {
    if (!PlatformUtils.isOhos) return;
    try {
      await _channel.invokeMethod<void>('release');
    } on MissingPluginException {
      // Ignore when native plugin is unavailable.
    } on PlatformException {
      // Ignore native release errors.
    }
  }
}
