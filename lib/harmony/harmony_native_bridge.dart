import 'dart:typed_data' show Uint8List;

import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:flutter/services.dart'
    show EventChannel, MethodChannel, MissingPluginException, PlatformException;

/// Direct `MethodChannel` / `EventChannel` bridge to HarmonyOS host plugins in
/// `ohos/entry/src/main/ets/bili_plugins/*` (with fallback to the federated
/// `com.piliplus.harmony/native` channel in `BiliHarmonyNativePlugin.ets`).
///
/// Using raw channels inside `lib/harmony/` keeps upstream `pubspec.yaml`
/// 100% untouched on Android/iOS/Desktop builds while giving HarmonyOS builds
/// full access to native Photos, System Share, Window/Device, AVSession, PiP,
/// Form Widget, and AssetStore Vault services.
abstract final class HarmonyNativeBridge {
  // Channel names matching `ohos/entry/src/main/ets/bili_plugins/*.ets`.
  static const MethodChannel mediaExportChannel = MethodChannel(
    'com.piliplus.harmony/media_export',
  );
  static const MethodChannel deviceChannel = MethodChannel(
    'com.piliplus.harmony/device',
  );
  static const MethodChannel nativeChannel = MethodChannel(
    'com.piliplus.harmony/native',
  );
  static const MethodChannel widgetChannel = MethodChannel(
    'com.piliplus.harmony/widget',
  );
  static const MethodChannel avSessionChannel = MethodChannel(
    'com.piliplus.harmony/avsession',
  );
  static const EventChannel avSessionEventChannel = EventChannel(
    'com.piliplus.harmony/avsession/events',
  );
  static const MethodChannel pipChannel = MethodChannel(
    'com.piliplus.harmony/pip',
  );
  static const EventChannel pipEventChannel = EventChannel(
    'com.piliplus.harmony/pip/events',
  );
  static const MethodChannel vaultChannel = MethodChannel(
    'com.piliplus.harmony/vault',
  );
  static const MethodChannel playerChannel = MethodChannel(
    'com.piliplus.harmony/player',
  );
  static const EventChannel playerEventChannel = EventChannel(
    'com.piliplus.harmony/player/events',
  );
  static const MethodChannel avMuxChannel = MethodChannel(
    'com.piliplus.harmony/avmux',
  );
  static const EventChannel avMuxEventChannel = EventChannel(
    'com.piliplus.harmony/avmux/events',
  );

  static Future<T?> _invoke<T>(
    MethodChannel primary,
    String method, {
    Map<String, Object?>? arguments,
    MethodChannel? fallback,
  }) async {
    if (!HarmonyPlatform.isNativeOhos) {
      return null;
    }
    try {
      return await primary.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      if (fallback == null) {
        return null;
      }
      try {
        return await fallback.invokeMethod<T>(method, arguments);
      } on MissingPluginException {
        return null;
      } on PlatformException {
        return null;
      }
    } on PlatformException {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Media Export & System Share (`BiliMediaExportPlugin.ets`)
  // ---------------------------------------------------------------------------

  /// Saves encoded image bytes to HarmonyOS Photos via
  /// `photoAccessHelper.showSingleAssetCreationDialogEx`.
  static Future<bool> saveImageToGallery({
    required Uint8List bytes,
    String ext = 'png',
    String title = 'PiliPlus',
  }) async {
    if (bytes.isEmpty) return false;
    final ok = await _invoke<bool>(
      mediaExportChannel,
      'saveImageToGallery',
      arguments: <String, Object?>{'bytes': bytes, 'ext': ext, 'title': title},
      fallback: nativeChannel,
    );
    return ok == true;
  }

  /// Opens HarmonyOS `systemShare.ShareController` with encoded image bytes.
  static Future<bool> shareImageBytes({
    required Uint8List bytes,
    String ext = 'png',
    String title = '分享图片',
  }) async {
    if (bytes.isEmpty) return false;
    final ok = await _invoke<bool>(
      mediaExportChannel,
      'shareImageBytes',
      arguments: <String, Object?>{'bytes': bytes, 'ext': ext, 'title': title},
      fallback: nativeChannel,
    );
    return ok == true;
  }

  /// Opens HarmonyOS `systemShare.ShareController` with plain text / URL.
  static Future<bool> shareText(
    String text, {
    String title = 'PiliPlus',
  }) async {
    if (text.isEmpty) return false;
    final ok = await _invoke<bool>(
      mediaExportChannel,
      'shareText',
      arguments: <String, Object?>{'text': text, 'title': title},
      fallback: nativeChannel,
    );
    return ok == true;
  }

  /// Opens HarmonyOS `systemShare.ShareController` with a local file path.
  static Future<bool> shareFile(
    String filePath, {
    String title = '分享文件',
  }) async {
    if (filePath.isEmpty) return false;
    final ok = await _invoke<bool>(
      mediaExportChannel,
      'shareFile',
      arguments: <String, Object?>{'filePath': filePath, 'title': title},
      fallback: nativeChannel,
    );
    return ok == true;
  }

  /// Exports a local file via HarmonyOS `DocumentViewPicker`.
  static Future<bool> exportFileWithPicker({
    required String sourcePath,
    required String fileName,
    String suffix = '.mp4',
  }) async {
    if (sourcePath.isEmpty) return false;
    final ok = await _invoke<bool>(
      mediaExportChannel,
      'exportFileWithPicker',
      arguments: <String, Object?>{
        'sourcePath': sourcePath,
        'fileName': fileName,
        'suffix': suffix,
      },
      fallback: nativeChannel,
    );
    return ok == true;
  }

  /// Writes arbitrary bytes via HarmonyOS `DocumentViewPicker`.
  static Future<bool> saveBytesWithPicker({
    required Uint8List bytes,
    required String fileName,
    String suffix = '.bin',
  }) async {
    if (bytes.isEmpty) return false;
    final ok = await _invoke<bool>(
      mediaExportChannel,
      'saveBytesWithPicker',
      arguments: <String, Object?>{
        'bytes': bytes,
        'fileName': fileName,
        'suffix': suffix,
      },
      fallback: nativeChannel,
    );
    return ok == true;
  }

  // ---------------------------------------------------------------------------
  // Device, Window, Orientation & Haptics (`BiliDevicePlugin.ets`)
  // ---------------------------------------------------------------------------

  static Future<double?> getBrightness() async {
    final value = await _invoke<num>(
      deviceChannel,
      'getBrightness',
      fallback: nativeChannel,
    );
    return value?.toDouble();
  }

  /// Sets window brightness in `[0.01, 1.0]`, or pass `< 0` to restore default.
  static Future<void> setBrightness(double brightness) async {
    await _invoke<void>(
      deviceChannel,
      'setBrightness',
      arguments: <String, Object?>{'brightness': brightness},
      fallback: nativeChannel,
    );
  }

  static Future<double?> getVolume() async {
    final value = await _invoke<num>(
      deviceChannel,
      'getVolume',
      fallback: nativeChannel,
    );
    return value?.toDouble();
  }

  static Future<void> setVolume(double volume) async {
    await _invoke<void>(
      deviceChannel,
      'setVolume',
      arguments: <String, Object?>{'volume': volume.clamp(0.0, 1.0)},
      fallback: nativeChannel,
    );
  }

  static Future<void> setKeepScreenOn(bool enabled) async {
    await _invoke<void>(
      deviceChannel,
      'setKeepScreenOn',
      arguments: <String, Object?>{'on': enabled},
      fallback: nativeChannel,
    );
  }

  /// Accepted values: `auto`, `portrait`, `landscapeLeft`, `landscapeRight`,
  /// `sensorLandscape`.
  static Future<void> setOrientation(String orientation) async {
    await _invoke<void>(
      deviceChannel,
      'setOrientation',
      arguments: <String, Object?>{'orientation': orientation},
      fallback: nativeChannel,
    );
  }

  static Future<void> setSystemBarsVisible(bool visible) async {
    await _invoke<void>(
      deviceChannel,
      'setSystemBarsVisible',
      arguments: <String, Object?>{'visible': visible},
      fallback: nativeChannel,
    );
  }

  static Future<void> setImmersiveStyle({
    required bool statusLight,
    required bool navLight,
  }) async {
    await _invoke<void>(
      deviceChannel,
      'setImmersiveStyle',
      arguments: <String, Object?>{
        'statusLight': statusLight,
        'navLight': navLight,
      },
      fallback: nativeChannel,
    );
  }

  static Future<void> haptic({int durationMs = 12}) async {
    await _invoke<void>(
      deviceChannel,
      'haptic',
      arguments: <String, Object?>{'durationMs': durationMs},
      fallback: nativeChannel,
    );
  }

  static Future<Map<String, Object?>?> getDeviceStatus() async {
    final map = await _invoke<Map<Object?, Object?>>(
      deviceChannel,
      'getDeviceStatus',
      fallback: nativeChannel,
    );
    return _stringKeyedMap(map);
  }

  static Future<Map<String, Object?>?> getDeviceInfo() async {
    final map = await _invoke<Map<Object?, Object?>>(
      deviceChannel,
      'getDeviceInfo',
      fallback: nativeChannel,
    );
    return _stringKeyedMap(map);
  }

  // ---------------------------------------------------------------------------
  // Window Material & Capabilities (`BiliHarmonyNativePlugin.ets`)
  // ---------------------------------------------------------------------------

  static Future<Map<String, Object?>?> getCapabilities() async {
    final map = await _invoke<Map<Object?, Object?>>(
      nativeChannel,
      'getCapabilities',
    );
    return _stringKeyedMap(map);
  }

  static Future<Map<String, Object?>?> getMaterialCapabilities() async {
    final map = await _invoke<Map<Object?, Object?>>(
      nativeChannel,
      'getMaterialCapabilities',
    );
    return _stringKeyedMap(map);
  }

  static Future<bool> configureWindowMaterial({
    String backgroundHex = '',
    bool fullScreenLayout = true,
  }) async {
    final ok = await _invoke<bool>(
      nativeChannel,
      'configureWindowMaterial',
      arguments: <String, Object?>{
        'backgroundHex': backgroundHex,
        'fullScreenLayout': fullScreenLayout,
      },
    );
    return ok == true;
  }

  // ---------------------------------------------------------------------------
  // Desktop Widget, AVSession, PiP & Vault (`Bili*Plugin.ets`)
  // ---------------------------------------------------------------------------

  static Future<bool> publishFollowUpdates({
    required bool loggedIn,
    required List<Map<String, Object?>> items,
    int? updatedAt,
  }) async {
    final ok = await _invoke<bool>(
      widgetChannel,
      'publishFollowUpdates',
      arguments: <String, Object?>{
        'loggedIn': loggedIn,
        'updatedAt': updatedAt ?? DateTime.now().millisecondsSinceEpoch,
        'items': items,
      },
    );
    return ok == true;
  }

  static Future<bool> clearFollowUpdates({bool loggedIn = false}) async {
    final ok = await _invoke<bool>(
      widgetChannel,
      'clearFollowUpdates',
      arguments: <String, Object?>{'loggedIn': loggedIn},
    );
    return ok == true;
  }

  static Future<Map<String, Object?>?> consumePendingWidgetRoute() async {
    final map = await _invoke<Map<Object?, Object?>>(
      widgetChannel,
      'consumePendingRoute',
    );
    return _stringKeyedMap(map);
  }

  static Future<bool> updateAvSession({
    required String assetId,
    required String title,
    String artist = '',
    String mediaImage = '',
    int durationMs = 0,
    int positionMs = 0,
    double speed = 1.0,
    required bool playing,
    bool keepBackground = false,
  }) async {
    final ok = await _invoke<bool>(
      avSessionChannel,
      'updateSession',
      arguments: <String, Object?>{
        'assetId': assetId,
        'title': title,
        'artist': artist,
        'mediaImage': mediaImage,
        'durationMs': durationMs,
        'positionMs': positionMs,
        'speed': speed,
        'playing': playing,
        'keepBackground': keepBackground,
      },
    );
    return ok == true;
  }

  static Future<bool> setBackgroundAudio(bool enabled) async {
    final ok = await _invoke<bool>(
      avSessionChannel,
      'setBackgroundAudio',
      arguments: <String, Object?>{'enabled': enabled},
    );
    return ok == true;
  }

  static Future<void> releaseAvSession() async {
    await _invoke<void>(avSessionChannel, 'release');
  }

  static Future<bool> isPipSupported() async {
    final ok = await _invoke<bool>(pipChannel, 'isSupported');
    return ok == true;
  }

  static Future<bool> enterPip() async {
    final ok = await _invoke<bool>(pipChannel, 'enterPip');
    return ok == true;
  }

  static Future<void> stopPip() async {
    await _invoke<void>(pipChannel, 'stopPip');
  }

  static Future<String> sealSecret(String plaintext) async {
    if (plaintext.isEmpty) return '';
    final sealed = await _invoke<String>(
      vaultChannel,
      'seal',
      arguments: <String, Object?>{'plaintext': plaintext},
    );
    return sealed ?? plaintext;
  }

  static Future<String> unsealSecret(String stored) async {
    if (stored.isEmpty) return '';
    final plain = await _invoke<String>(
      vaultChannel,
      'unseal',
      arguments: <String, Object?>{'stored': stored},
    );
    return plain ?? stored;
  }

  static Map<String, Object?>? _stringKeyedMap(Map<Object?, Object?>? raw) {
    if (raw == null) return null;
    final out = <String, Object?>{};
    raw.forEach((Object? key, Object? value) {
      if (key != null) {
        out[key.toString()] = value;
      }
    });
    return out;
  }
}
