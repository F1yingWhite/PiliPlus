import 'package:flutter/services.dart';

/// HarmonyOS system photo gallery save, systemShare, and document picker export.
///
/// Backed by `BiliMediaExportPlugin` (`com.piliplus.harmony/media_export`) in the
/// OHOS host with automatic fallback to `BiliHarmonyNativePlugin`
/// (`com.piliplus.harmony/native`).
class HarmonyMediaExport {
  HarmonyMediaExport._();

  static const MethodChannel _hostChannel = MethodChannel('com.piliplus.harmony/media_export');
  static const MethodChannel _nativeChannel = MethodChannel('com.piliplus.harmony/native');

  static Future<T?> _invokeWithFallback<T>(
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

  /// Saves encoded image bytes (PNG/JPEG/WebP/GIF) to HarmonyOS Photos via
  /// `photoAccessHelper.showSingleAssetCreationDialogEx` (no storage permission needed).
  static Future<bool> saveImageToGallery({
    required Uint8List bytes,
    String ext = 'png',
    String title = 'PiliPlus',
  }) async {
    if (bytes.isEmpty) return false;
    final ok = await _invokeWithFallback<bool>('saveImageToGallery', <String, Object?>{
      'bytes': bytes,
      'ext': ext,
      'title': title,
    });
    return ok == true;
  }

  /// Invokes HarmonyOS `systemShare.ShareController` with plain text / URL.
  static Future<bool> shareText(
    String text, {
    String title = 'PiliPlus',
  }) async {
    if (text.isEmpty) return false;
    final ok = await _invokeWithFallback<bool>('shareText', <String, Object?>{
      'text': text,
      'title': title,
    });
    return ok == true;
  }

  /// Invokes HarmonyOS `systemShare.ShareController` with in-memory image bytes
  /// (ideal for Reply Share cards and video frame snapshots).
  static Future<bool> shareImageBytes({
    required Uint8List bytes,
    String ext = 'png',
    String title = '分享图片',
  }) async {
    if (bytes.isEmpty) return false;
    final ok = await _invokeWithFallback<bool>('shareImageBytes', <String, Object?>{
      'bytes': bytes,
      'ext': ext,
      'title': title,
    });
    return ok == true;
  }

  /// Invokes HarmonyOS `systemShare.ShareController` for a local file path.
  static Future<bool> shareFile(
    String filePath, {
    String title = '分享文件',
  }) async {
    if (filePath.isEmpty) return false;
    final ok = await _invokeWithFallback<bool>('shareFile', <String, Object?>{
      'filePath': filePath,
      'title': title,
    });
    return ok == true;
  }

  /// Copies a local file to a user-chosen destination via `DocumentViewPicker`.
  static Future<bool> exportFileWithPicker({
    required String sourcePath,
    required String fileName,
    String suffix = '.mp4',
  }) async {
    if (sourcePath.isEmpty) return false;
    final ok = await _invokeWithFallback<bool>('exportFileWithPicker', <String, Object?>{
      'sourcePath': sourcePath,
      'fileName': fileName,
      'suffix': suffix,
    });
    return ok == true;
  }

  /// Writes arbitrary bytes to a user-chosen destination via `DocumentViewPicker`.
  static Future<bool> saveBytesWithPicker({
    required Uint8List bytes,
    required String fileName,
    String suffix = '.bin',
  }) async {
    if (bytes.isEmpty) return false;
    final res = await _invokeWithFallback<Object?>('saveBytesWithPicker', <String, Object?>{
      'bytes': bytes,
      'fileName': fileName,
      'suffix': suffix,
    });
    return res == true || (res is String && res.isNotEmpty);
  }
}
