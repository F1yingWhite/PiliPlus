library bili_harmony_native;

export 'src/harmony_device.dart';
export 'src/harmony_material_bridge.dart';
export 'src/harmony_media_export.dart';
export 'src/harmony_player_bridge.dart';

import 'package:flutter/services.dart';

/// Unified entry point for HarmonyOS native capabilities.
///
/// Safe to import and call on any platform: calls return null/false/defaults
/// when running outside HarmonyOS (e.g. Android/iOS/Desktop/Web).
class BiliHarmonyNative {
  BiliHarmonyNative._();

  static const MethodChannel channel = MethodChannel('com.piliplus.harmony/native');

  /// Returns HarmonyOS platform version string, or null if not running on OHOS.
  static Future<String?> getPlatformVersion() async {
    try {
      return await channel.invokeMethod<String>('getPlatformVersion');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Queries basic HarmonyOS host capabilities (API level, liquid glass, PiP, mpv).
  static Future<Map<String, Object?>> getCapabilities() async {
    try {
      final result = await channel.invokeMapMethod<String, Object?>('getCapabilities');
      return result ?? const <String, Object?>{};
    } on MissingPluginException {
      return const <String, Object?>{};
    } on PlatformException {
      return const <String, Object?>{};
    }
  }
}
