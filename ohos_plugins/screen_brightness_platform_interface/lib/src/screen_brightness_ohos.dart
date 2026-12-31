import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Platform interface matching `screen_brightness_platform_interface` 2.1.x.
abstract class ScreenBrightnessPlatform {
  ScreenBrightnessPlatform();

  /// The default instance of [ScreenBrightnessPlatform] to use.
  ///
  /// Platform-specific plugins can override this with their own implementation.
  static ScreenBrightnessPlatform instance = MethodChannelScreenBrightness();

  /// Returns current system screen brightness (`[0.0, 1.0]`).
  Future<double> get system =>
      throw UnimplementedError('system has not been implemented.');

  /// Sets system screen brightness (`[0.0, 1.0]`).
  Future<void> setSystemScreenBrightness(double brightness) =>
      throw UnimplementedError(
        'setSystemScreenBrightness() has not been implemented.',
      );

  /// Stream of system screen brightness updates.
  Stream<double> get onSystemScreenBrightnessChanged =>
      throw UnimplementedError(
        'onSystemScreenBrightnessChanged has not been implemented.',
      );

  /// Returns current application window brightness (`[0.0, 1.0]`).
  Future<double> get application =>
      throw UnimplementedError('application has not been implemented.');

  /// Sets application window brightness (`[0.0, 1.0]`).
  Future<void> setApplicationScreenBrightness(double brightness) =>
      throw UnimplementedError(
        'setApplicationScreenBrightness() has not been implemented.',
      );

  /// Resets application window brightness back to the system default.
  Future<void> resetApplicationScreenBrightness() => throw UnimplementedError(
    'resetApplicationScreenBrightness() has not been implemented.',
  );

  /// Stream of application screen brightness updates.
  Stream<double> get onApplicationScreenBrightnessChanged =>
      throw UnimplementedError(
        'onApplicationScreenBrightnessChanged has not been implemented.',
      );

  /// Returns whether application screen brightness has been overridden.
  Future<bool> get hasApplicationScreenBrightnessChanged =>
      throw UnimplementedError(
        'hasApplicationScreenBrightnessChanged has not been implemented.',
      );

  /// Returns whether application brightness auto-resets on lifecycle change.
  Future<bool> get isAutoReset =>
      throw UnimplementedError('isAutoReset has not been implemented.');

  /// Enables or disables automatic reset of application brightness on
  /// app lifecycle transitions.
  Future<void> setAutoReset(bool isAutoReset) =>
      throw UnimplementedError('setAutoReset() has not been implemented.');

  /// Returns whether brightness changes are animated (iOS/macOS compat).
  Future<bool> get isAnimate =>
      throw UnimplementedError('isAnimate has not been implemented.');

  /// Configures brightness animation preference (iOS/macOS compat).
  Future<void> setAnimate(bool isAnimate) =>
      throw UnimplementedError('setAnimate() has not been implemented.');

  /// Returns whether the platform allows changing system brightness.
  Future<bool> get canChangeSystemBrightness => throw UnimplementedError(
    'canChangeSystemBrightness has not been implemented.',
  );
}

/// HarmonyOS (OHOS) implementation of [ScreenBrightnessPlatform] backed by
/// `BiliDevicePlugin` (`com.piliplus.harmony/device`).
class MethodChannelScreenBrightness extends ScreenBrightnessPlatform
    with WidgetsBindingObserver {
  MethodChannelScreenBrightness();

  static const MethodChannel _hostChannel = MethodChannel(
    'com.piliplus.harmony/device',
  );
  static const MethodChannel _nativeChannel = MethodChannel(
    'com.piliplus.harmony/native',
  );

  final StreamController<double> _systemBrightnessController =
      StreamController<double>.broadcast();
  final StreamController<double> _applicationBrightnessController =
      StreamController<double>.broadcast();

  double? _applicationBrightness;
  double _lastKnownBrightness = 0.5;
  bool _hasApplicationChanged = false;
  bool _isAutoReset = true;
  bool _isAnimate = true;
  bool _observerAttached = false;
  int _mutationGen = 0;

  Future<T?> _invoke<T>(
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

  void _syncLifecycleObserver() {
    final shouldObserve = _isAutoReset && _hasApplicationChanged;
    if (shouldObserve == _observerAttached) {
      return;
    }
    try {
      final binding = WidgetsBinding.instance;
      if (shouldObserve) {
        binding.addObserver(this);
        _observerAttached = true;
      } else {
        binding.removeObserver(this);
        _observerAttached = false;
      }
    } catch (_) {
      // WidgetsBinding may not be initialized yet if called early in main().
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_isAutoReset || !_hasApplicationChanged) {
      return;
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(resetApplicationScreenBrightness());
    }
  }

  Future<double> _readHostBrightness() async {
    final gen = _mutationGen;
    final value = await _invoke<num>('getBrightness');
    if (value != null && gen == _mutationGen) {
      final parsed = value.toDouble();
      if (parsed.isFinite) {
        _lastKnownBrightness = parsed.clamp(0.0, 1.0);
      }
    }
    return _lastKnownBrightness;
  }

  @override
  Future<double> get system => _readHostBrightness();

  @override
  Future<void> setSystemScreenBrightness(double brightness) async {
    if (!brightness.isFinite) return;
    final clamped = brightness.clamp(0.01, 1.0);
    final gen = ++_mutationGen;
    _lastKnownBrightness = clamped;
    _applicationBrightness = clamped;
    _hasApplicationChanged = true;
    _syncLifecycleObserver();
    await _invoke<void>('setBrightness', <String, Object?>{
      'brightness': clamped,
    });
    if (gen == _mutationGen && _systemBrightnessController.hasListener) {
      _systemBrightnessController.add(clamped);
    }
  }

  @override
  Stream<double> get onSystemScreenBrightnessChanged =>
      _systemBrightnessController.stream;

  @override
  Future<double> get application async {
    if (_hasApplicationChanged && _applicationBrightness != null) {
      return _applicationBrightness!;
    }
    return _readHostBrightness();
  }

  @override
  Future<void> setApplicationScreenBrightness(double brightness) async {
    if (!brightness.isFinite) return;
    final clamped = brightness.clamp(0.01, 1.0);
    final gen = ++_mutationGen;
    _applicationBrightness = clamped;
    _lastKnownBrightness = clamped;
    _hasApplicationChanged = true;
    _syncLifecycleObserver();
    await _invoke<void>('setBrightness', <String, Object?>{
      'brightness': clamped,
    });
    if (gen == _mutationGen && _applicationBrightnessController.hasListener) {
      _applicationBrightnessController.add(clamped);
    }
  }

  @override
  Future<void> resetApplicationScreenBrightness() async {
    final gen = ++_mutationGen;
    _applicationBrightness = null;
    _hasApplicationChanged = false;
    _syncLifecycleObserver();
    // Negative value tells BiliDevicePlugin to pass -1 to win.setWindowBrightness(),
    // restoring system-managed window brightness.
    await _invoke<void>('setBrightness', <String, Object?>{'brightness': -1.0});
    if (gen != _mutationGen) {
      return;
    }
    final restored = await _readHostBrightness();
    if (gen == _mutationGen && _applicationBrightnessController.hasListener) {
      _applicationBrightnessController.add(restored);
    }
  }

  @override
  Stream<double> get onApplicationScreenBrightnessChanged =>
      _applicationBrightnessController.stream;

  @override
  Future<bool> get hasApplicationScreenBrightnessChanged async =>
      _hasApplicationChanged;

  @override
  Future<bool> get isAutoReset async => _isAutoReset;

  @override
  Future<void> setAutoReset(bool isAutoReset) async {
    _isAutoReset = isAutoReset;
    _syncLifecycleObserver();
  }

  @override
  Future<bool> get isAnimate async => _isAnimate;

  @override
  Future<void> setAnimate(bool isAnimate) async {
    _isAnimate = isAnimate;
  }

  @override
  Future<bool> get canChangeSystemBrightness async => false;
}
