import 'dart:async' show FutureOr;
import 'dart:io' show File, Platform;
import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/permission_handler.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:live_photo_maker/live_photo_maker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:saver_gallery/saver_gallery.dart';
import 'package:share_plus/share_plus.dart';

abstract final class ImageUtils {
  static bool silentDownImg = Pref.silentDownImg;
  static final _albumPath = Platform.isAndroid
      ? 'Pictures/${Constants.appName}'
      : Constants.appName;
  static final _videoAlbumPath = Platform.isAndroid
      ? 'Movies/${Constants.appName}'
      : Constants.appName;

  static const _mediaStoreExtensions = <String>{
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'heic',
    'heif',
    'avif',
    'bmp',
    'mp4',
    'mov',
    'mkv',
    'webm',
  };

  static String _normalizedExt(String filePath) {
    final raw = path.extension(filePath);
    if (raw.length <= 1) return '';
    return raw.substring(1).toLowerCase();
  }

  static String _ensureFileNameExt(String fileName, String ext) {
    final currentExt = _normalizedExt(fileName);
    if (currentExt == ext) {
      return fileName;
    }
    final base = currentExt.isEmpty
        ? fileName
        : fileName.substring(0, fileName.length - currentExt.length - 1);
    final safeBase = base.isEmpty ? 'media' : base;
    return '$safeBase.$ext';
  }

  static Future<String> _sniffMediaExtension(
    File file, {
    bool isVideo = false,
  }) async {
    try {
      final raf = await file.open();
      final Uint8List header;
      try {
        header = await raf.read(16);
      } finally {
        await raf.close();
      }
      if (header.length >= 3 &&
          header[0] == 0xFF &&
          header[1] == 0xD8 &&
          header[2] == 0xFF) {
        return 'jpg';
      }
      if (header.length >= 4 &&
          header[0] == 0x89 &&
          header[1] == 0x50 &&
          header[2] == 0x4E &&
          header[3] == 0x47) {
        return 'png';
      }
      if (header.length >= 4 &&
          header[0] == 0x47 &&
          header[1] == 0x49 &&
          header[2] == 0x46 &&
          header[3] == 0x38) {
        return 'gif';
      }
      if (header.length >= 12 &&
          header[0] == 0x52 &&
          header[1] == 0x49 &&
          header[2] == 0x46 &&
          header[3] == 0x46 &&
          header[8] == 0x57 &&
          header[9] == 0x45 &&
          header[10] == 0x50 &&
          header[11] == 0x42) {
        return 'webp';
      }
      if (header.length >= 2 && header[0] == 0x42 && header[1] == 0x4D) {
        return 'bmp';
      }
      if (header.length >= 12 &&
          header[4] == 0x66 &&
          header[5] == 0x74 &&
          header[6] == 0x79 &&
          header[7] == 0x70) {
        final brand = String.fromCharCodes(header.sublist(8, 12)).toLowerCase();
        switch (brand) {
          case 'avif' || 'avis':
            return 'avif';
          case 'heic' || 'heix' || 'hevc' || 'hevx' || 'heim' || 'heis':
            return 'heic';
          case 'mif1' || 'msf1' || 'heif':
            return 'heif';
          case 'qt  ':
            return 'mov';
          default:
            return 'mp4';
        }
      }
      if (header.length >= 4 &&
          header[0] == 0x1A &&
          header[1] == 0x45 &&
          header[2] == 0xDF &&
          header[3] == 0xA3) {
        return 'mkv';
      }
    } catch (_) {}
    return isVideo ? 'mp4' : 'jpg';
  }

  static Future<({String filePath, String fileName, File? tempFile})>
  _prepareAndroidMediaStoreFile({
    required String filePath,
    required String fileName,
    bool isVideo = false,
  }) async {
    if (!Platform.isAndroid) {
      return (filePath: filePath, fileName: fileName, tempFile: null);
    }
    final pathExt = _normalizedExt(filePath);
    if (_mediaStoreExtensions.contains(pathExt)) {
      final nameExt = _normalizedExt(fileName);
      final normalizedName = _mediaStoreExtensions.contains(nameExt)
          ? fileName
          : _ensureFileNameExt(fileName, pathExt);
      return (filePath: filePath, fileName: normalizedName, tempFile: null);
    }
    final sniffedExt = await _sniffMediaExtension(
      File(filePath),
      isVideo: isVideo,
    );
    final tempPath = path.join(
      tmpDirPath,
      'pili_ms_${DateTime.now().microsecondsSinceEpoch}_${Utils.generateRandomString(6)}.$sniffedExt',
    );
    final tempFile = await File(filePath).copy(tempPath);
    return (
      filePath: tempFile.path,
      fileName: _ensureFileNameExt(fileName, sniffedExt),
      tempFile: tempFile,
    );
  }

  // 图片分享
  static Future<void> onShareImg(String url) async {
    final trimmedUrl = url.trim();
    if (trimmedUrl.isEmpty) {
      SmartDialog.showToast('图片地址为空');
      return;
    }
    try {
      SmartDialog.showLoading();
      final res = await CacheManager.manager.getSingleFile(
        trimmedUrl.http2https,
      );
      if (PlatformUtils.isOhos) {
        final bytes = await res.readAsBytes();
        final rawExt =
            path.extension(trimmedUrl.split('?').first).replaceFirst('.', '');
        SmartDialog.dismiss(status: SmartStatus.loading);
        await ShareUtils.shareImageBytes(
          bytes,
          ext: rawExt.isNotEmpty ? rawExt : 'jpg',
          title: '分享图片',
        );
        return;
      }
      SmartDialog.dismiss(status: SmartStatus.loading);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(res.path)],
          sharePositionOrigin: await ShareUtils.sharePositionOrigin,
        ),
      );
    } catch (e) {
      SmartDialog.dismiss(status: SmartStatus.loading);
      SmartDialog.showToast(e.toString());
    }
  }

  // 获取存储权限
  static Future<bool> requestPer() async {
    final status = Platform.isAndroid
        ? await Permission.storage.request()
        : await Permission.photos.request();
    if (status == PermissionStatus.denied ||
        status == PermissionStatus.permanentlyDenied) {
      SmartDialog.show(
        builder: (context) => AlertDialog(
          title: const Text('提示'),
          content: const Text('存储权限未授权'),
          actions: [
            TextButton(
              onPressed: () {
                SmartDialog.dismiss();
                openAppSettings();
              },
              child: const Text('去授权'),
            ),
          ],
        ),
      );
      return false;
    } else {
      return true;
    }
  }

  static FutureOr<bool> checkPermissionDependOnSdkInt() {
    if (PlatformUtils.isOhos) {
      return true;
    }
    if (Platform.isAndroid) {
      if (DeviceUtils.sdkInt < 29) {
        return requestPer();
      } else {
        return true;
      }
    }
    return requestPer();
  }

  static Future<bool> downloadLivePhoto({
    required String url,
    required String liveUrl,
    required int width,
    required int height,
  }) async {
    String? videoPath;
    try {
      if (PlatformUtils.isMobile && !await checkPermissionDependOnSdkInt()) {
        return false;
      }
      if (!silentDownImg) SmartDialog.showLoading(msg: '正在下载');

      String videoName = "video_${Utils.getFileName(liveUrl)}";
      videoPath = '$tmpDirPath/$videoName';

      final res = await Request().downloadFile(liveUrl.http2https, videoPath);
      if (res.statusCode != 200) {
        await File(videoPath).tryDel();
        throw '${res.statusCode}';
      }

      if (Platform.isIOS) {
        final imageFile = await CacheManager.manager.getSingleFile(
          url.http2https,
        );
        if (!silentDownImg) SmartDialog.showLoading(msg: '正在保存');
        bool success = await LivePhotoMaker.create(
          coverImage: imageFile.path,
          imagePath: null,
          voicePath: videoPath,
          width: width,
          height: height,
        ).whenComplete(File(videoPath).tryDel);
        if (success) {
          SmartDialog.showToast(' 已保存 ');
        } else {
          SmartDialog.showToast('保存失败');
          return false;
        }
      } else {
        if (!silentDownImg) SmartDialog.showLoading(msg: '正在保存');
        try {
          return await saveFileImg(
            filePath: videoPath,
            fileName: videoName,
            needToast: true,
            isVideo: true,
          );
        } finally {
          await File(videoPath).tryDel();
        }
      }
      return true;
    } catch (err) {
      if (videoPath != null) {
        await File(videoPath).tryDel();
      }
      SmartDialog.showToast(err.toString());
      return false;
    } finally {
      if (!silentDownImg) SmartDialog.dismiss(status: SmartStatus.loading);
    }
  }

  static Future<bool> downloadImg(List<String> imgList) async {
    final validList = imgList
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (validList.isEmpty) {
      return false;
    }
    if (PlatformUtils.isMobile && !await checkPermissionDependOnSdkInt()) {
      return false;
    }
    if (!silentDownImg) {
      SmartDialog.showLoading(msg: '正在下载原图');
    }
    final futures = validList.map((url) async {
      final name = Utils.getFileName(url);
      final file = await CacheManager.manager.getSingleFile(url.http2https);
      return (file, name);
    });
    final List<(File, String)> result;
    try {
      try {
        result = await Future.wait(
          futures,
          eagerError: true,
        );
      } catch (e) {
        SmartDialog.showToast('保存失败');
        return false;
      }
      if (PlatformUtils.isMobile) {
        final saveList = <SaveFileData>[];
        final tempFiles = <File>[];
        try {
          for (final i in result) {
            final prepared = await _prepareAndroidMediaStoreFile(
              filePath: i.$1.path,
              fileName: i.$2,
            );
            if (prepared.tempFile != null) {
              tempFiles.add(prepared.tempFile!);
            }
            saveList.add(
              SaveFileData(
                filePath: prepared.filePath,
                fileName: prepared.fileName,
                albumPath: _albumPath,
              ),
            );
          }
          final saveRes = await SaverGallery.saveFiles(
            saveList,
            skipIfExists: false,
          );
          if (!saveRes.isSuccess) {
            SmartDialog.showToast(
              saveRes.errorMessage?.isNotEmpty == true
                  ? saveRes.errorMessage!
                  : '取消或保存失败',
            );
            return false;
          }
        } finally {
          for (final tempFile in tempFiles) {
            await tempFile.tryDel();
          }
        }
      } else {
        final uri = await FilePicker.pickDirectory();
        final dst = uri?.toFilePath();
        if (dst == null) {
          SmartDialog.showToast('取消保存');
          return false;
        }
        await Future.wait([
          for (final (src, name) in result)
            src.copy(path.join(dst, name)),
        ]);
      }
      SmartDialog.showToast(' 已保存 ');
      return true;
    } catch (e) {
      SmartDialog.showToast('保存失败：$e');
      return false;
    } finally {
      if (!silentDownImg) SmartDialog.dismiss(status: .loading);
    }
  }

  static final _suffixRegex = RegExp(
    r'\.(jpg|jpeg|png|webp|gif|avif)$',
    caseSensitive: false,
  );
  static String safeThumbnailUrl(String? src, {int quality = 1}) {
    if (src != null && _suffixRegex.hasMatch(src)) {
      return thumbnailUrl(src, quality: quality);
    }
    return src.http2https;
  }

  static final _thumbRegex = RegExp(
    r'(@(\d+[a-z]_?)*)(\..*)?$',
    caseSensitive: false,
  );
  static String thumbnailUrl(String? src, {int quality = 1}) {
    if (src == null || src.isEmpty) return '';

    quality = math.max(quality, GlobalData().imgQuality);
    if (quality != 100 && !src.contains('?')) {
      bool hasMatch = false;
      src = src.splitMapJoin(
        _thumbRegex,
        onMatch: (match) {
          hasMatch = true;
          String suffix = match.group(3) ?? '.webp';
          return '${match.group(1)}_${quality}q$suffix';
        },
        onNonMatch: (String str) {
          return str;
        },
      );
      if (!hasMatch) {
        src += '@${quality}q.webp';
      }
    }
    return src.http2https;
  }

  static Future<SaveResult?> saveByteImg({
    required Uint8List bytes,
    required String fileName,
    String ext = 'png',
    bool showLoading = true,
  }) async {
    if (PlatformUtils.isMobile && !await checkPermissionDependOnSdkInt()) {
      return null;
    }
    SaveResult? res;
    fileName += '.$ext';
    try {
      if (PlatformUtils.isMobile) {
        if (showLoading) SmartDialog.showLoading(msg: '正在保存');
        res = await SaverGallery.saveImage(
          bytes,
          fileName: fileName,
          albumPath: _albumPath,
          skipIfExists: false,
        );
        if (showLoading) SmartDialog.dismiss(status: SmartStatus.loading);
        if (res.isSuccess) {
          SmartDialog.showToast(' 已保存 ');
        } else {
          SmartDialog.showToast('保存失败，${res.errorMessage}');
        }
      } else {
        if (showLoading) SmartDialog.dismiss(status: SmartStatus.loading);
        final savePath = await FilePicker.saveFile(
          fileName: fileName,
          bytes: Uint8List(0),
        );
        if (savePath == null) {
          SmartDialog.showToast("取消保存");
          return null;
        }
        await File(savePath.toFilePath()).writeAsBytes(bytes);
        SmartDialog.showToast(' 已保存 ');
        res = const SaveResult(true, null);
      }
    } catch (e) {
      SmartDialog.showToast('保存失败：$e');
    } finally {
      if (showLoading) SmartDialog.dismiss(status: SmartStatus.loading);
    }
    return res;
  }

  static Future<bool> saveFileImg({
    required String filePath,
    required String fileName,
    bool needToast = false,
    bool isVideo = false,
  }) async {
    if (PlatformUtils.isMobile && !await checkPermissionDependOnSdkInt()) {
      return false;
    }
    final file = File(filePath);
    // ignore: avoid_slow_async_io
    if (!await file.exists()) {
      SmartDialog.showToast("文件不存在");
      return false;
    }
    try {
      SaveResult? res;
      if (PlatformUtils.isMobile) {
        File? tempFile;
        try {
          final prepared = await _prepareAndroidMediaStoreFile(
            filePath: filePath,
            fileName: fileName,
            isVideo: isVideo,
          );
          tempFile = prepared.tempFile;
          res = await SaverGallery.saveFile(
            filePath: prepared.filePath,
            fileName: prepared.fileName,
            albumPath: isVideo ? _videoAlbumPath : _albumPath,
            skipIfExists: false,
          );
        } finally {
          if (tempFile != null) {
            await tempFile.tryDel();
          }
        }
      } else {
        final savePath = await FilePicker.saveFile(
          fileName: fileName,
          bytes: Uint8List(0),
        );
        if (savePath == null) {
          SmartDialog.showToast("取消保存");
          return false;
        }
        await file.moveOrCopy(savePath.toFilePath());
        res = const SaveResult(true, null);
      }
      if (needToast) {
        if (res.isSuccess) {
          SmartDialog.showToast(' 已保存 ');
        } else {
          SmartDialog.showToast('保存失败，${res.errorMessage}');
        }
      }
      return res.isSuccess;
    } catch (e) {
      SmartDialog.showToast('保存失败：$e');
      return false;
    }
  }
}
