import 'dart:io' show Platform;
import 'dart:typed_data' show Uint8List;

import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/rendering.dart' show Rect;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:share_plus/share_plus.dart';

abstract final class ShareUtils {
  static const MethodChannel _ohosExportChannel = MethodChannel(
    'com.piliplus.harmony/media_export',
  );

  static bool? _isIpad;
  static Future<bool> get isIpad async {
    if (!Platform.isIOS) return false;
    return _isIpad ??= (await DeviceInfoPlugin().iosInfo).model
        .toLowerCase()
        .contains('ipad');
  }

  static Future<Rect?> get sharePositionOrigin async {
    if (await isIpad) {
      final screenSize = DeviceUtils.size;
      return Rect.fromLTRB(0, 0, screenSize.width, screenSize.height / 2);
    }
    return null;
  }

  static final RegExp _trailingUrlRegExp = RegExp(r'(https?://\S+)\s*$');

  static ({String content, String title, String description})
  _parseOhosSharePayload(
    String text, {
    String? title,
    String? description,
  }) {
    final trimmed = text.trim();
    final match = _trailingUrlRegExp.firstMatch(trimmed);
    if (match != null) {
      final url = match.group(1)!;
      var prefix = trimmed.substring(0, match.start).trimRight();
      if (prefix.endsWith('-')) {
        prefix = prefix.substring(0, prefix.length - 1).trimRight();
      }
      if (prefix.isNotEmpty) {
        String parsedTitle = prefix;
        String parsedDesc = '';
        final upIdx = prefix.lastIndexOf('UP主:');
        if (upIdx > 0) {
          parsedTitle = prefix.substring(0, upIdx).trimRight();
          parsedDesc = prefix.substring(upIdx).trim();
        }
        return (
          content: url,
          title: (title != null && title.isNotEmpty) ? title : parsedTitle,
          description: (description != null && description.isNotEmpty)
              ? description
              : parsedDesc,
        );
      }
      return (
        content: url,
        title: (title != null && title.isNotEmpty) ? title : url,
        description: description ?? '',
      );
    }
    return (
      content: text,
      title: (title != null && title.isNotEmpty) ? title : trimmed,
      description: description ?? '',
    );
  }

  static Future<void> shareText(
    String text, {
    String? title,
    String? description,
  }) async {
    if (PlatformUtils.isDesktop) {
      Utils.copyText(text);
      return;
    }
    try {
      if (PlatformUtils.isOhos) {
        final payload = _parseOhosSharePayload(
          text,
          title: title,
          description: description,
        );
        await _ohosExportChannel.invokeMethod<bool>(
          'shareText',
          <String, Object>{
            'text': payload.content,
            'title': payload.title,
            'description': payload.description,
          },
        );
        return;
      }
      await SharePlus.instance.share(
        ShareParams(text: text, sharePositionOrigin: await sharePositionOrigin),
      );
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }

  static Future<void> shareImageBytes(
    Uint8List bytes, {
    String ext = 'png',
    String title = '分享图片',
    String description = '',
  }) async {
    if (bytes.isEmpty) return;
    if (PlatformUtils.isOhos) {
      try {
        await _ohosExportChannel.invokeMethod<bool>(
          'shareImageBytes',
          <String, Object>{
            'bytes': bytes,
            'ext': ext,
            'title': title,
            'description': description,
          },
        );
      } catch (e) {
        SmartDialog.showToast(e.toString());
      }
    }
  }
}
