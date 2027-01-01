import 'dart:io' show Directory, File;
import 'dart:isolate' show Isolate;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:path/path.dart' as path;

Future<Directory> _cacheDirectoryProvider() async {
  if (PlatformUtils.isDesktop) {
    return Directory(path.join(tmpDirPath, Constants.appName));
  }
  return Directory(tmpDirPath);
}

(int, bool) _scanDirSizeSync(String rootPath, String? skipDirPath) {
  int total = 0;
  bool skippedCacheDir = false;
  try {
    final root = Directory(rootPath);
    if (!root.existsSync()) return (0, false);
    for (final child in root.listSync(recursive: false, followLinks: false)) {
      if (child is File) {
        try {
          total += child.lengthSync();
        } catch (_) {}
      } else if (child is Directory) {
        if (skipDirPath != null && path.equals(child.path, skipDirPath)) {
          skippedCacheDir = true;
          continue;
        }
        try {
          for (final entry in child.listSync(
            recursive: true,
            followLinks: false,
          )) {
            if (entry is File) {
              try {
                total += entry.lengthSync();
              } catch (_) {}
            }
          }
        } catch (_) {}
      }
    }
  } catch (_) {}
  return (total, skippedCacheDir);
}

abstract final class CacheManager {
  static late final DefaultCacheManager manager;
  static Future<void>? _initFuture;
  static bool _initialized = false;

  static Future<void> ensureInitialized() {
    if (_initialized) return Future.value();
    final existing = _initFuture;
    if (existing != null) return existing;
    late final Future<void> future;
    future = DefaultCacheManager.init(
      maxNrOfCacheLength: Pref.maxCacheSize.toInt(),
      cacheDirectoryProvider: _cacheDirectoryProvider,
    ).then((i) {
      if (!_initialized) {
        manager = i;
        _initialized = true;
      }
    }).catchError((Object error, StackTrace stackTrace) {
      if (identical(_initFuture, future)) {
        _initFuture = null;
      }
      Error.throwWithStackTrace(error, stackTrace);
    });
    return _initFuture = future;
  }

  // 获取缓存目录
  @pragma('vm:notify-debugger-on-exception')
  static Future<int> loadApplicationCache() async {
    try {
      if (!_initialized) {
        await ensureInitialized();
      }
      if (PlatformUtils.isDesktop) {
        return manager.getTotalLength();
      }

      return await getTotalSizeOfFilesInDir(Directory(tmpDirPath));
    } catch (_) {}
    return 0;
  }

  // 循环计算文件的大小
  @pragma('vm:notify-debugger-on-exception')
  static Future<int> getTotalSizeOfFilesInDir(Directory file) async {
    try {
      final rootPath = file.path;
      final cacheDir = _initialized ? manager.cacheDir : null;
      final (otherBytes, skippedCacheDir) = await Isolate.run(
        () => _scanDirSizeSync(rootPath, cacheDir),
      );
      if (skippedCacheDir && _initialized) {
        try {
          return otherBytes + manager.getTotalLength();
        } catch (_) {}
      }
      return otherBytes;
    } catch (_) {}
    return 0;
  }

  // 清除 Library/Caches 目录及文件缓存
  @pragma('vm:notify-debugger-on-exception')
  static Future<void> clearLibraryCache() async {
    try {
      if (_initialized) {
        await manager.emptyCache();
      }
      if (PlatformUtils.isDesktop) return;

      final tempDirectory = Directory(tmpDirPath);
      // ignore: avoid_slow_async_io
      if (await tempDirectory.exists()) {
        final cacheDir = _initialized ? manager.cacheDir : null;
        final activeCutoff = DateTime.now().subtract(
          const Duration(minutes: 10),
        );
        await for (final file in tempDirectory.list(
          recursive: false,
          followLinks: false,
        )) {
          if (cacheDir != null &&
              file is Directory &&
              path.equals(file.path, cacheDir)) {
            continue;
          }
          if (path.basename(file.path).startsWith('pili-avmux-')) {
            try {
              // ignore: avoid_slow_async_io
              final stat = await file.stat();
              if (stat.modified.isAfter(activeCutoff)) {
                continue;
              }
            } catch (_) {
              continue;
            }
          }
          try {
            await file.delete(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
