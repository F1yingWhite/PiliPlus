import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Callback signature for platform-native gallery save (e.g., OHOS `PhotoLibrarySaver`).
typedef HarmonyPhotoSaver =
    Future<bool> Function(Uint8List pngBytes, String fileName);

/// Callback signature for platform-native share sheet (e.g., OHOS `systemShare`).
typedef HarmonyImageSharer =
    Future<bool> Function(
      Uint8List pngBytes,
      String fileName,
      String? shareText,
    );

/// Captures [HarmonyReplyShareCard] at high DPI (`3.0x`, GPU-safe 4096px cap)
/// and dispatches save/share operations with pluggable HarmonyOS native hooks.
abstract final class HarmonyReplyShareExporter {
  /// Matches `ReplyShareCard.ets`'s 4096px texture ceiling so tall cards never
  /// fail rasterization on mobile/OHOS GPUs.
  static const double maxTextureEdgePx = 4096.0;

  /// Optional native HarmonyOS photo gallery saver injected by `ohos_plugins`.
  static HarmonyPhotoSaver? nativePhotoSaver;

  /// Optional native HarmonyOS share sheet handler injected by `ohos_plugins`.
  static HarmonyImageSharer? nativeImageSharer;

  /// Captures the [RepaintBoundary] attached to [boundaryKey] into PNG bytes.
  static Future<Uint8List> captureCardPng(
    GlobalKey boundaryKey, {
    double pixelRatio = 3.0,
  }) async {
    final context = boundaryKey.currentContext;
    if (context == null) {
      throw StateError('评论分享卡片尚未完成渲染，请稍后重试');
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      throw StateError('未找到有效的评论卡片截图边界');
    }

    // Clamp pixelRatio so neither width nor height exceeds 4096px.
    final logicalSize = renderObject.size;
    var effectiveRatio = pixelRatio;
    if (logicalSize.width > 0.0 && logicalSize.height > 0.0) {
      final maxW = maxTextureEdgePx / logicalSize.width;
      final maxH = maxTextureEdgePx / logicalSize.height;
      effectiveRatio = math.min(pixelRatio, math.min(maxW, maxH));
      effectiveRatio = effectiveRatio.clamp(1.0, pixelRatio);
    }

    final ui.Image image = await renderObject.toImage(
      pixelRatio: effectiveRatio,
    );
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('评论图片编码失败，请重试');
      }
      return byteData.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// Generates a clean deterministic filename (`PiliPlus_reply_<rpid>_<ts>`).
  static String buildFileName({required int rpid}) {
    final now = DateTime.now();
    final stamp =
        '${now.year}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';
    return '${Constants.appName}_reply_${rpid}_$stamp';
  }

  /// Saves [pngBytes] to the system photo gallery.
  ///
  /// Uses [customSaver] -> [nativePhotoSaver] -> PiliPlus [ImageUtils.saveByteImg].
  static Future<bool> saveToGallery(
    Uint8List pngBytes, {
    required String fileName,
    HarmonyPhotoSaver? customSaver,
  }) async {
    final saver = customSaver ?? nativePhotoSaver;
    if (saver != null) {
      return saver(pngBytes, fileName);
    }

    if (PlatformUtils.isMobile &&
        !await ImageUtils.checkPermissionDependOnSdkInt()) {
      return false;
    }

    final result = await ImageUtils.saveByteImg(
      bytes: pngBytes,
      fileName: fileName,
      ext: 'png',
      showLoading: false,
    );
    return result?.isSuccess ?? false;
  }

  /// Shares [pngBytes] via the platform share sheet.
  ///
  /// Uses [customSharer] -> [nativeImageSharer] -> [SharePlus].
  static Future<bool> shareImage(
    Uint8List pngBytes, {
    required String fileName,
    String? shareText,
    HarmonyImageSharer? customSharer,
  }) async {
    final sharer = customSharer ?? nativeImageSharer;
    if (sharer != null) {
      return sharer(pngBytes, fileName, shareText);
    }

    try {
      XFile shareFile;
      if (!kIsWeb) {
        final tempDir = await getTemporaryDirectory();
        final filePath = '${tempDir.path}/$fileName.png';
        final file = File(filePath);
        await file.writeAsBytes(pngBytes, flush: true);
        shareFile = XFile(
          filePath,
          mimeType: 'image/png',
          name: '$fileName.png',
        );
      } else {
        shareFile = XFile.fromData(
          pngBytes,
          mimeType: 'image/png',
          name: '$fileName.png',
        );
      }

      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[shareFile],
          text: shareText,
          sharePositionOrigin: await ShareUtils.sharePositionOrigin,
        ),
      );
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('HarmonyReplyShareExporter.shareImage failed: $e');
      }
      return false;
    }
  }
}
