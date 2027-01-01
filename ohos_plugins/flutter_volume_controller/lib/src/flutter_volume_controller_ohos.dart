import 'dart:async';

import 'package:flutter/services.dart';

/// Audio stream types matching `flutter_volume_controller` 2.x API.
enum AudioStream {
  voiceCall,
  system,
  ring,
  music,
  alarm,
  notification,
  bluetoothSco,
}

/// iOS audio session categories matching `flutter_volume_controller` 2.x API.
enum AudioSessionCategory {
  ambient,
  soloAmbient,
  playback,
  record,
  playAndRecord,
  multiRoute,
}

/// HarmonyOS (OHOS) implementation of `FlutterVolumeController` bridged to
/// `BiliDevicePlugin` (`com.piliplus.harmony/device`).
abstract final class FlutterVolumeController {
  static const MethodChannel _hostChannel = MethodChannel(
    'com.piliplus.harmony/device',
  );
  static const MethodChannel _nativeChannel = MethodChannel(
    'com.piliplus.harmony/native',
  );
  static const EventChannel _volumeEventChannel = EventChannel(
    'com.piliplus.harmony/volume',
  );

  static final StreamController<double> _volumeController =
      StreamController<double>.broadcast(
        onListen: _ensureNativeVolumeStream,
        onCancel: _stopNativeVolumeStream,
      );
  static StreamSubscription<double>? _listenerSubscription;
  static StreamSubscription<Object?>? _nativeVolumeSubscription;
  static int _volumeMutationGen = 0;
  static DateTime? _lastProgrammaticSetAt;

  static bool _showSystemUI = true;
  static double _lastVolume = 0.5;
  static double _volumeBeforeMute = 0.5;
  static AudioStream _androidAudioStream = AudioStream.music;
  static AudioSessionCategory _iosCategory = AudioSessionCategory.ambient;

  /// Whether the system volume HUD is shown when volume changes.
  static bool get showSystemUI => _showSystemUI;

  static Future<T?> _invoke<T>(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    try {
      return await _hostChannel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      try {
        return await _nativeChannel.invokeMethod<T>(method, arguments);
      } on MissingPluginException {
        return null;
      } on PlatformException {
        return null;
      }
    } on PlatformException {
      return null;
    }
  }

  /// Reads the current normalized media volume (`[0.0, 1.0]`) from HarmonyOS
  /// `@kit.AudioKit` `AudioVolumeManager`.
  static Future<double?> getVolume({
    AudioStream stream = AudioStream.music,
  }) async {
    final gen = _volumeMutationGen;
    final value = await _invoke<num>('getVolume');
    if (value != null && gen == _volumeMutationGen) {
      final parsed = value.toDouble();
      if (parsed.isFinite) {
        _lastVolume = parsed.clamp(0.0, 1.0);
      }
    }
    return _lastVolume;
  }

  /// Sets normalized media volume (`[0.0, 1.0]`).
  ///
  /// `BiliDevicePlugin` maps the normalized level to the HarmonyOS media stream
  /// range and updates the hidden `@kit.AudioKit` `AVVolumePanel` hosted in
  /// `Index.ets` to adjust real system media volume.
  static Future<void> setVolume(
    double volume, {
    AudioStream stream = AudioStream.music,
  }) async {
    if (!volume.isFinite) return;
    final clamped = volume.clamp(0.0, 1.0);
    _volumeMutationGen++;
    _lastProgrammaticSetAt = DateTime.now();
    _lastVolume = clamped;
    if (clamped > 0.0) {
      _volumeBeforeMute = clamped;
    }
    await _invoke<void>('setVolume', <String, Object?>{'volume': clamped});
    if (_volumeController.hasListener) {
      _volumeController.add(clamped);
    }
  }

  /// Raises volume by [step] (`[0.0, 1.0]`).
  static Future<void> raiseVolume(
    double step, {
    AudioStream stream = AudioStream.music,
  }) async {
    final current = await getVolume(stream: stream) ?? _lastVolume;
    await setVolume((current + step).clamp(0.0, 1.0), stream: stream);
  }

  /// Lowers volume by [step] (`[0.0, 1.0]`).
  static Future<void> lowerVolume(
    double step, {
    AudioStream stream = AudioStream.music,
  }) async {
    final current = await getVolume(stream: stream) ?? _lastVolume;
    await setVolume((current - step).clamp(0.0, 1.0), stream: stream);
  }

  /// Returns whether the stream is currently muted.
  static Future<bool?> getMute({AudioStream stream = AudioStream.music}) async {
    final current = await getVolume(stream: stream) ?? _lastVolume;
    return current <= 0.0;
  }

  /// Mutes or unmutes the audio stream.
  static Future<void> setMute(
    bool isMuted, {
    AudioStream stream = AudioStream.music,
  }) async {
    if (isMuted) {
      if (_nativeVolumeSubscription == null) {
        await getVolume(stream: stream);
      }
      if (_lastVolume > 0.0) {
        _volumeBeforeMute = _lastVolume;
      }
      await setVolume(0.0, stream: stream);
    } else {
      final target = _volumeBeforeMute > 0.0 ? _volumeBeforeMute : 0.5;
      await setVolume(target, stream: stream);
    }
  }

  /// Toggles mute state.
  static Future<void> toggleMute({
    AudioStream stream = AudioStream.music,
  }) async {
    final muted = await getMute(stream: stream) ?? false;
    await setMute(!muted, stream: stream);
  }

  /// Controls whether system volume UI should be shown.
  static Future<void> updateShowSystemUI(bool show) async {
    _showSystemUI = show;
  }

  /// Returns the selected Android audio stream (no-op compatibility on OHOS).
  static Future<AudioStream?> getAndroidAudioStream() async =>
      _androidAudioStream;

  /// Sets the Android audio stream (no-op compatibility on OHOS).
  static Future<void> setAndroidAudioStream({
    AudioStream stream = AudioStream.music,
  }) async {
    _androidAudioStream = stream;
  }

  /// Returns the selected iOS audio session category (no-op compatibility on OHOS).
  static Future<AudioSessionCategory?> getIOSAudioSessionCategory() async =>
      _iosCategory;

  /// Sets the iOS audio session category (no-op compatibility on OHOS).
  static Future<void> setIOSAudioSessionCategory({
    AudioSessionCategory category = AudioSessionCategory.ambient,
  }) async {
    _iosCategory = category;
  }

  static void _ensureNativeVolumeStream() {
    if (_nativeVolumeSubscription != null) return;
    try {
      _nativeVolumeSubscription = _volumeEventChannel
          .receiveBroadcastStream()
          .listen(
            (Object? event) {
              if (event is num) {
                final parsed = event.toDouble();
                if (!parsed.isFinite) return;
                final clamped = parsed.clamp(0.0, 1.0);
                // Suppress immediate quantized echo from our own programmatic setVolume().
                final lastSet = _lastProgrammaticSetAt;
                if (lastSet != null &&
                    DateTime.now().difference(lastSet).inMilliseconds < 180 &&
                    (clamped - _lastVolume).abs() <= 0.04) {
                  return;
                }
                _volumeMutationGen++;
                _lastVolume = clamped;
                if (clamped > 0.0) {
                  _volumeBeforeMute = clamped;
                }
                if (_volumeController.hasListener) {
                  _volumeController.add(clamped);
                }
              }
            },
            onError: (Object _) {
              _nativeVolumeSubscription?.cancel();
              _nativeVolumeSubscription = null;
            },
            onDone: () {
              _nativeVolumeSubscription = null;
            },
            cancelOnError: true,
          );
    } catch (_) {
      _nativeVolumeSubscription = null;
    }
  }

  static void _stopNativeVolumeStream() {
    _listenerSubscription = null;
    _nativeVolumeSubscription?.cancel();
    _nativeVolumeSubscription = null;
  }

  /// Registers a volume change listener.
  ///
  /// Replaces any previously registered listener to match upstream
  /// `flutter_volume_controller` single-listener lifecycle semantics.
  static StreamSubscription<double>? addListener(
    void Function(double) listener, {
    AudioStream stream = AudioStream.music,
    AudioSessionCategory category = AudioSessionCategory.ambient,
    bool emitOnStart = true,
  }) {
    _iosCategory = category;
    final oldSub = _listenerSubscription;
    final sub = _volumeController.stream.listen(listener);
    _listenerSubscription = sub;
    oldSub?.cancel();
    _ensureNativeVolumeStream();
    if (emitOnStart) {
      final gen = _volumeMutationGen;
      getVolume(stream: stream)
          .then((value) {
            if (value != null &&
                gen == _volumeMutationGen &&
                _volumeController.hasListener &&
                identical(_listenerSubscription, sub)) {
              listener(value);
            }
          })
          .catchError((Object _) {});
    }
    return sub;
  }

  /// Removes the active volume change listener, if any.
  static void removeListener() {
    _listenerSubscription?.cancel();
    _listenerSubscription = null;
    _stopNativeVolumeStream();
  }
}
