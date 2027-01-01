import 'dart:async';

import 'package:flutter/services.dart';

/// Legacy orientation enum retained for upstream compatibility.
enum NativeDeviceOrientation {
  portraitUp,
  portraitDown,
  landscapeLeft,
  landscapeRight,
  unknown,
}

/// Orientation event payload emitted by
/// [NativeDeviceOrientationPlatform.onOrientationChanged], matching PiliPlus's
/// `flutter_native_device_orientation` fork.
class OrientationParams {
  const OrientationParams({required this.orientation, this.isAutoRotate});

  final DeviceOrientation orientation;
  final bool? isAutoRotate;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OrientationParams &&
          orientation == other.orientation &&
          isAutoRotate == other.isAutoRotate;

  @override
  int get hashCode => Object.hash(orientation, isAutoRotate);

  @override
  String toString() =>
      'OrientationParams(orientation: $orientation, '
      'isAutoRotate: $isAutoRotate)';
}

/// Platform interface matching PiliPlus's `native_device_orientation` fork.
abstract class NativeDeviceOrientationPlatform {
  NativeDeviceOrientationPlatform();

  /// Default HarmonyOS implementation.
  static NativeDeviceOrientationPlatform instance =
      MethodChannelNativeDeviceOrientation();

  /// Stream of device orientation updates.
  Stream<OrientationParams> onOrientationChanged({
    bool useSensor = false,
    bool checkIsAutoRotate = false,
    int? angleDegrees,
    DeviceOrientation defaultOrientation = DeviceOrientation.portraitUp,
  }) => throw UnimplementedError(
    'onOrientationChanged() has not been implemented.',
  );

  /// Queries the current device orientation once.
  Future<DeviceOrientation> orientation({
    bool useSensor = false,
    DeviceOrientation defaultOrientation = DeviceOrientation.portraitUp,
  }) => throw UnimplementedError('orientation() has not been implemented.');

  /// Pauses sensor updates if active.
  Future<void> pause() async {}

  /// Resumes sensor updates if paused.
  Future<void> resume() async {}
}

/// HarmonyOS (OHOS) implementation of [NativeDeviceOrientationPlatform].
///
/// Subscribes lazily to `EventChannel('com.piliplus.harmony/orientation')`
/// when available and swallows `MissingPluginException` cleanly so callers
/// receive a valid broadcast [Stream<OrientationParams>] without throwing on
/// hosts that do not register an accelerometer orientation stream.
class MethodChannelNativeDeviceOrientation
    extends NativeDeviceOrientationPlatform {
  MethodChannelNativeDeviceOrientation();

  static const MethodChannel _methodChannel = MethodChannel(
    'com.piliplus.harmony/device',
  );
  static const EventChannel _eventChannel = EventChannel(
    'com.piliplus.harmony/orientation',
  );

  StreamController<OrientationParams>? _controller;
  StreamSubscription<Object?>? _nativeSubscription;
  DeviceOrientation _lastOrientation = DeviceOrientation.portraitUp;
  bool _hasNativeOrientation = false;
  bool _checkIsAutoRotate = false;
  int? _angleDegrees;
  bool _paused = false;

  static DeviceOrientation? _parseOrientation(Object? raw) {
    if (raw is int && raw >= 0 && raw < DeviceOrientation.values.length) {
      return DeviceOrientation.values[raw];
    }
    switch (raw?.toString()) {
      case 'portraitUp':
      case '0':
        return DeviceOrientation.portraitUp;
      case 'landscapeLeft':
      case '1':
        return DeviceOrientation.landscapeLeft;
      case 'portraitDown':
      case '2':
        return DeviceOrientation.portraitDown;
      case 'landscapeRight':
      case '3':
        return DeviceOrientation.landscapeRight;
      default:
        return null;
    }
  }

  void _startNativeStream() {
    if (_nativeSubscription != null || _paused) return;
    try {
      final stream = _eventChannel.receiveBroadcastStream(<String, Object?>{
        'checkIsAutoRotate': _checkIsAutoRotate,
        'angleDegrees': _angleDegrees,
      });
      _nativeSubscription = stream.listen(
        (Object? event) {
          if (_paused) return;
          if (event is Map<Object?, Object?>) {
            final orientation = _parseOrientation(event['orientation']);
            if (orientation != null) {
              _lastOrientation = orientation;
              _hasNativeOrientation = true;
              final rawAuto = event['isAutoRotate'];
              _controller?.add(
                OrientationParams(
                  orientation: orientation,
                  isAutoRotate: rawAuto is bool ? rawAuto : null,
                ),
              );
            }
          } else {
            final orientation = _parseOrientation(event);
            if (orientation != null) {
              _lastOrientation = orientation;
              _hasNativeOrientation = true;
              _controller?.add(OrientationParams(orientation: orientation));
            }
          }
        },
        onError: (Object _) {
          // Swallow MissingPluginException / PlatformException when the OHOS
          // host has not registered an orientation EventChannel.
          _nativeSubscription?.cancel();
          _nativeSubscription = null;
          _hasNativeOrientation = false;
        },
        onDone: () {
          _nativeSubscription = null;
          _hasNativeOrientation = false;
        },
        cancelOnError: true,
      );
    } catch (_) {
      _nativeSubscription = null;
      _hasNativeOrientation = false;
    }
  }

  void _stopNativeStream() {
    _nativeSubscription?.cancel();
    _nativeSubscription = null;
    _hasNativeOrientation = false;
  }

  @override
  Stream<OrientationParams> onOrientationChanged({
    bool useSensor = false,
    bool checkIsAutoRotate = false,
    int? angleDegrees,
    DeviceOrientation defaultOrientation = DeviceOrientation.portraitUp,
  }) {
    final configChanged =
        _checkIsAutoRotate != checkIsAutoRotate ||
        _angleDegrees != angleDegrees;
    _checkIsAutoRotate = checkIsAutoRotate;
    _angleDegrees = angleDegrees;
    if (_nativeSubscription == null) {
      _lastOrientation = defaultOrientation;
    }
    _controller ??= StreamController<OrientationParams>.broadcast(
      onListen: _startNativeStream,
      onCancel: () {
        _paused = false;
        _stopNativeStream();
      },
    );
    if (!(_controller?.hasListener ?? false)) {
      _paused = false;
    }
    if (configChanged && _nativeSubscription != null) {
      _stopNativeStream();
      if (!_paused && (_controller?.hasListener ?? false)) {
        _startNativeStream();
      }
    }
    return _controller!.stream;
  }

  @override
  Future<DeviceOrientation> orientation({
    bool useSensor = false,
    DeviceOrientation defaultOrientation = DeviceOrientation.portraitUp,
  }) async {
    if (useSensor && _nativeSubscription != null && _hasNativeOrientation) {
      return _lastOrientation;
    }
    try {
      final raw = await _methodChannel.invokeMethod<Object?>('getOrientation');
      final parsed = _parseOrientation(raw);
      if (parsed != null) {
        if (_nativeSubscription == null || !_hasNativeOrientation) {
          _lastOrientation = parsed;
        }
        return parsed;
      }
    } catch (_) {}
    if (_nativeSubscription != null && _hasNativeOrientation) {
      return _lastOrientation;
    }
    return defaultOrientation;
  }

  @override
  Future<void> pause() async {
    _paused = true;
    _stopNativeStream();
  }

  @override
  Future<void> resume() async {
    _paused = false;
    if (_controller?.hasListener ?? false) {
      _startNativeStream();
    }
  }
}

/// Compatibility wrapper mirroring upstream `NativeDeviceOrientationCommunicator`.
class NativeDeviceOrientationCommunicator {
  NativeDeviceOrientationCommunicator();

  Stream<OrientationParams> onOrientationChanged({
    bool useSensor = false,
    bool checkIsAutoRotate = false,
    int? angleDegrees,
    DeviceOrientation defaultOrientation = DeviceOrientation.portraitUp,
  }) => NativeDeviceOrientationPlatform.instance.onOrientationChanged(
    useSensor: useSensor,
    checkIsAutoRotate: checkIsAutoRotate,
    angleDegrees: angleDegrees,
    defaultOrientation: defaultOrientation,
  );

  Future<DeviceOrientation> orientation({
    bool useSensor = false,
    DeviceOrientation defaultOrientation = DeviceOrientation.portraitUp,
  }) => NativeDeviceOrientationPlatform.instance.orientation(
    useSensor: useSensor,
    defaultOrientation: defaultOrientation,
  );

  Future<void> pause() => NativeDeviceOrientationPlatform.instance.pause();

  Future<void> resume() => NativeDeviceOrientationPlatform.instance.resume();
}
