import 'dart:io' show Directory, File;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

Future<Directory> _cacheDirectoryProvider() async {
  if (PlatformUtils.isDesktop) {
    return Directory(path.join(tmpDirPath, Constants.appName));
  }
  return Directory(tmpDirPath);
}

abstract final class CacheManager {
  static late final DefaultCacheManager manager;

  static Future<void> ensureInitialized() => DefaultCacheManager.init(
    maxNrOfCacheLength: Pref.maxCacheSize.toInt(),
    cacheDirectoryProvider: _cacheDirectoryProvider,
  ).then((i) => manager = i);

  // 获取缓存目录
  @pragma('vm:notify-debugger-on-exception')
  static Future<int> loadApplicationCache() async {
    try {
      if (PlatformUtils.isDesktop) {
        return manager.getTotalLength();
      }

      final Directory tempDirectory = await getTemporaryDirectory();
      // ignore: avoid_slow_async_io
      if (await tempDirectory.exists()) {
        return await getTotalSizeOfFilesInDir(tempDirectory);
      }
    } catch (_) {}
    return 0;
  }

  // 循环计算文件的大小
  @pragma('vm:notify-debugger-on-exception')
  static Future<int> getTotalSizeOfFilesInDir(Directory file) async {
    int total = 0;
    try {
      await for (final child in file.list(
        recursive: false,
        followLinks: false,
      )) {
        if (child is File) {
          try {
            total += await child.length();
          } catch (_) {}
        } else if (child is Directory) {
          if (path.equals(child.path, manager.cacheDir)) {
            try {
              total += manager.getTotalLength();
            } catch (_) {}
          } else {
            try {
              await for (final i in child.list(
                recursive: true,
                followLinks: false,
              )) {
                if (i is File) {
                  try {
                    total += await i.length();
                  } catch (_) {}
                }
              }
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    return total;
  }

  // 清除 Library/Caches 目录及文件缓存
  @pragma('vm:notify-debugger-on-exception')
  static Future<void> clearLibraryCache() async {
    try {
      await manager.emptyCache();
      if (PlatformUtils.isDesktop) return;

      final tempDirectory = await getTemporaryDirectory();
      // ignore: avoid_slow_async_io
      if (await tempDirectory.exists()) {
        await for (final file in tempDirectory.list(
          recursive: false,
          followLinks: false,
        )) {
          if (file is Directory && path.equals(file.path, manager.cacheDir)) {
            continue;
          }
          try {
            await file.delete(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
