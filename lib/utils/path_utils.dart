import 'dart:io' show Directory, Platform, Process, ProcessStartMode;

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart'
    show getExternalStorageDirectory;

late final String tmpDirPath;

late final String appSupportDirPath;

String? _downloadPath;
Future<String>? _initDownPathFuture;
int _downloadPathGen = 0;

String get downloadPath {
  final current = _downloadPath;
  if (current != null) return current;
  if (PlatformUtils.isDesktop) {
    final customDownPath = Pref.downloadPath;
    if (customDownPath != null && customDownPath.isNotEmpty) {
      return customDownPath;
    }
  }
  return defDownloadPath;
}

set downloadPath(String value) {
  _downloadPathGen++;
  _downloadPath = value;
  _initDownPathFuture = null;
}

String get defDownloadPath =>
    path.join(appSupportDirPath, PathUtils.downloadDir);

abstract final class PathUtils {
  static const videoNameType1 = '0.mp4';
  static const _fileExt = '.m4s';
  static const audioNameType2 = 'audio$_fileExt';
  static const videoNameType2 = 'video$_fileExt';
  static const coverName = 'cover.jpg';
  static const danmakuName = 'danmaku.pb';
  static const downloadDir = 'download';
  static const subtitleDir = 'subtitles';
  static const subtitleExt = '.subtitle';

  static Future<String> ensureDownloadPath() {
    final current = _downloadPath;
    if (current != null) {
      return Future.value(current);
    }
    final existing = _initDownPathFuture;
    if (existing != null) {
      return existing;
    }
    final gen = _downloadPathGen;
    late final Future<String> future;
    future = _resolveDownloadPath().then((resolved) {
      if (gen == _downloadPathGen) {
        _downloadPath = resolved;
        return resolved;
      }
      return downloadPath;
    }).whenComplete(() {
      if (identical(_initDownPathFuture, future)) {
        _initDownPathFuture = null;
      }
    });
    return _initDownPathFuture = future;
  }

  static Future<String> _resolveDownloadPath() async {
    if (PlatformUtils.isDesktop) {
      final customDownPath = Pref.downloadPath;
      if (customDownPath != null && customDownPath.isNotEmpty) {
        try {
          final dir = Directory(customDownPath);
          // ignore: avoid_slow_async_io
          if (!await dir.exists()) {
            await dir.create(recursive: true);
          }
          return customDownPath;
        } catch (e) {
          await GStorage.setting.delete(SettingBoxKey.downloadPath);
          if (kDebugMode) {
            debugPrint('download path error: $e');
          }
          return defDownloadPath;
        }
      }
      return defDownloadPath;
    } else if (Platform.isAndroid) {
      try {
        final externalStorageDirPath =
            (await getExternalStorageDirectory())?.path;
        return externalStorageDirPath != null
            ? path.join(externalStorageDirPath, downloadDir)
            : defDownloadPath;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('download path error: $e');
        }
        return defDownloadPath;
      }
    } else {
      return defDownloadPath;
    }
  }

  static String buildShadersAbsolutePath(
    String baseDirectory,
    List<String> shaders,
  ) {
    return shaders
        .map((shader) => path.join(baseDirectory, shader))
        .join(Platform.isWindows ? ';' : ':');
  }

  static Future<void> openDir(String dirPath) async {
    try {
      final String executable;
      if (Platform.isWindows) {
        executable = 'explorer';
      } else if (Platform.isMacOS) {
        executable = 'open';
      } else if (Platform.isLinux) {
        executable = 'xdg-open';
      } else {
        throw UnimplementedError();
      }
      if (Platform.isLinux) {
        await Process.start(
          executable,
          [dirPath],
          mode: ProcessStartMode.detached,
        );
      } else {
        await Process.run(executable, [dirPath]);
      }
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }
}
