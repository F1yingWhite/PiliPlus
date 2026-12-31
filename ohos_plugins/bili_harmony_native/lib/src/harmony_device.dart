import 'package:flutter/services.dart';

/// Window orientation modes supported by HarmonyOS `@kit.ArkUI` window APIs.
enum HarmonyOrientation {
  auto,
  portrait,
  landscapeLeft,
  landscapeRight,
  sensorLandscape,
}

/// Device battery and connectivity snapshot from HarmonyOS kits.
class HarmonyDeviceStatus {
  const HarmonyDeviceStatus({
    required this.batteryLevel,
    required this.charging,
    required this.network,
  });

  final int batteryLevel;
  final bool charging;
  final String network;
}

/// Device hardware / OS metadata from `@kit.BasicServicesKit`.
class HarmonyDeviceInfo {
  const HarmonyDeviceInfo({
    required this.brand,
    required this.model,
    required this.osVersion,
    required this.abi,
  });

  final String brand;
  final String model;
  final String osVersion;
  final String abi;
}

/// HarmonyOS window, screen brightness, system volume, wakelock, immersive
/// system bars, orientation, haptic feedback, and device info bridge.
class HarmonyDevice {
  HarmonyDevice._();

  static const MethodChannel _hostChannel = MethodChannel('com.piliplus.harmony/device');
  static const MethodChannel _nativeChannel = MethodChannel('com.piliplus.harmony/native');

  static Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _hostChannel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      try {
        return await _nativeChannel.invokeMethod<T>(method, args);
      } on MissingPluginException {
        return null;
      } on PlatformException {
        return null;
      }
    } on PlatformException {
      return null;
    }
  }

  static Future<double> getBrightness() async {
    final value = await _invoke<num>('getBrightness');
    return value?.toDouble() ?? 0.5;
  }

  /// Sets window brightness in `[0.01, 1.0]`, or pass `< 0` to restore system default.
  static Future<void> setBrightness(double brightness) async {
    await _invoke<void>('setBrightness', <String, Object?>{
      'brightness': brightness,
    });
  }

  static Future<double> getVolume() async {
    final value = await _invoke<num>('getVolume');
    return value?.toDouble() ?? 0.5;
  }

  static Future<void> setVolume(double volume) async {
    await _invoke<void>('setVolume', <String, Object?>{
      'volume': volume.clamp(0.0, 1.0),
    });
  }

  static Future<void> setKeepScreenOn(bool enabled) async {
    await _invoke<void>('setKeepScreenOn', <String, Object?>{
      'on': enabled,
    });
  }

  static Future<void> setOrientation(HarmonyOrientation orientation) async {
    await _invoke<void>('setOrientation', <String, Object?>{
      'orientation': orientation.name,
    });
  }

  static Future<void> setSystemBarsVisible(bool visible) async {
    await _invoke<void>('setSystemBarsVisible', <String, Object?>{
      'visible': visible,
    });
  }

  static Future<void> setImmersiveStyle({
    required bool statusLight,
    required bool navLight,
  }) async {
    await _invoke<void>('setImmersiveStyle', <String, Object?>{
      'statusLight': statusLight,
      'navLight': navLight,
    });
  }

  static Future<void> haptic({int durationMs = 12}) async {
    await _invoke<void>('haptic', <String, Object?>{
      'durationMs': durationMs,
    });
  }

  /// Moves the HarmonyOS UIAbility smoothly to the background without terminating it.
  static Future<bool> moveToBackground() async {
    return (await _invoke<bool>('moveToBackground')) == true;
  }

  static Future<HarmonyDeviceStatus?> getDeviceStatus() async {
    final map = await _invoke<Map<Object?, Object?>>('getDeviceStatus');
    if (map == null) return null;
    return HarmonyDeviceStatus(
      batteryLevel: (map['batteryLevel'] as num?)?.toInt() ?? 100,
      charging: map['charging'] == true,
      network: map['network']?.toString() ?? 'none',
    );
  }

  static Future<HarmonyDeviceInfo?> getDeviceInfo() async {
    final map = await _invoke<Map<Object?, Object?>>('getDeviceInfo');
    if (map == null) return null;
    return HarmonyDeviceInfo(
      brand: map['brand']?.toString() ?? '',
      model: map['model']?.toString() ?? '',
      osVersion: map['osVersion']?.toString() ?? '',
      abi: map['abi']?.toString() ?? '',
    );
  }
}
