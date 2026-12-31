import 'dart:io';

import 'package:flutter/services.dart';

/// Result of a gallery save operation matching `saver_gallery` 5.x API.
class SaveResult {
  const SaveResult(
    this.isSuccess,
    this.errorMessage, {
    this.savedUri,
    this.savedUris = const <String>[],
  });

  final bool isSuccess;
  final String? errorMessage;
  final String? savedUri;
  final List<String> savedUris;

  @override
  String toString() =>
      'SaveResult(isSuccess: $isSuccess, errorMessage: $errorMessage, '
      'savedUri: $savedUri)';
}

/// Descriptor for batch saving local files via [SaverGallery.saveFiles].
class SaveFileData {
  const SaveFileData({
    required this.filePath,
    required this.fileName,
    this.albumPath,
    this.androidRelativePath,
  });

  final String filePath;
  final String fileName;
  final String? albumPath;
  final String? androidRelativePath;
}

/// Descriptor for batch saving in-memory image bytes via [SaverGallery.saveImages].
class SaveImageData {
  const SaveImageData({
    required this.bytes,
    required this.fileName,
    this.albumPath,
    this.androidRelativePath,
    this.quality = 80,
  });

  final Uint8List bytes;
  final String fileName;
  final String? albumPath;
  final String? androidRelativePath;
  final int quality;
}

/// HarmonyOS (OHOS) implementation of `SaverGallery` bridged to
/// `BiliMediaExportPlugin` (`com.piliplus.harmony/media_export`).
abstract final class SaverGallery {
  static const MethodChannel _hostChannel = MethodChannel(
    'com.piliplus.harmony/media_export',
  );
  static const MethodChannel _nativeChannel = MethodChannel(
    'com.piliplus.harmony/native',
  );
  static final RegExp _pathSeparatorPattern = RegExp(r'[/\\]');

  static const Set<String> _imageExtensions = <String>{
    'png',
    'jpg',
    'jpeg',
    'webp',
    'gif',
    'bmp',
    'heic',
    'heif',
    'avif',
  };

  static const Set<String> _videoExtensions = <String>{
    'mp4',
    'mov',
    'mkv',
    'webm',
    'm4v',
    '3gp',
    'ts',
    'flv',
  };

  static Future<T?> _invoke<T>(
    String method,
    Map<String, Object?> arguments,
  ) async {
    try {
      return await _hostChannel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return _nativeChannel.invokeMethod<T>(method, arguments);
    }
  }

  static (String title, String ext) _splitFileName(
    String fileName, {
    String? fallbackPath,
    String defaultExt = 'png',
  }) {
    final trimmed = fileName.trim();
    final dot = trimmed.lastIndexOf('.');
    if (dot > 0 && dot < trimmed.length - 1) {
      final title = trimmed.substring(0, dot);
      final ext = trimmed.substring(dot + 1).toLowerCase();
      return (title.isEmpty ? 'PiliPlus' : title, ext);
    }
    if (fallbackPath != null && fallbackPath.isNotEmpty) {
      final pathDot = fallbackPath.lastIndexOf('.');
      final slash = fallbackPath.lastIndexOf(_pathSeparatorPattern);
      if (pathDot > slash && pathDot < fallbackPath.length - 1) {
        final ext = fallbackPath.substring(pathDot + 1).toLowerCase();
        return (trimmed.isEmpty ? 'PiliPlus' : trimmed, ext);
      }
    }
    return (trimmed.isEmpty ? 'PiliPlus' : trimmed, defaultExt);
  }

  /// Saves encoded image [imageBytes] to the HarmonyOS system Photos gallery
  /// via `photoAccessHelper.showSingleAssetCreationDialogEx`.
  static Future<SaveResult> saveImage(
    Uint8List imageBytes, {
    int quality = 80,
    required String fileName,
    String? albumPath,
    String? androidRelativePath,
    bool skipIfExists = false,
  }) async {
    if (imageBytes.isEmpty) {
      return const SaveResult(false, 'Image bytes are empty');
    }
    final (title, ext) = _splitFileName(fileName);
    try {
      final ok = await _invoke<bool>('saveImageToGallery', <String, Object?>{
        'bytes': imageBytes,
        'ext': ext,
        'title': title,
      });
      if (ok == true) {
        return const SaveResult(true, null);
      }
      return const SaveResult(false, 'Save cancelled or failed');
    } on PlatformException catch (e) {
      return SaveResult(false, e.message ?? e.code);
    } on MissingPluginException catch (e) {
      return SaveResult(false, e.message ?? 'Media export plugin unavailable');
    } catch (e) {
      return SaveResult(false, e.toString());
    }
  }

  static String _normalizeFilePath(String raw) {
    if (!raw.startsWith('file://')) return raw;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'file') return raw;
    try {
      if (uri.authority.isEmpty) {
        return uri.toFilePath();
      }
      if (uri.path.isNotEmpty) {
        final decodedPath = Uri.decodeComponent(uri.path);
        return Uri(scheme: 'file', path: decodedPath).toFilePath();
      }
    } catch (_) {
      if (uri.path.isNotEmpty) {
        try {
          return Uri.decodeComponent(uri.path);
        } catch (_) {
          return uri.path;
        }
      }
    }
    return raw;
  }

  /// Saves a local file at [filePath] to HarmonyOS Photos (for image files)
  /// or via `DocumentViewPicker` (`exportFileWithPicker`) for videos/other media.
  static Future<SaveResult> saveFile({
    required String filePath,
    required String fileName,
    String? albumPath,
    String? androidRelativePath,
    bool skipIfExists = false,
  }) async {
    if (filePath.isEmpty) {
      return const SaveResult(false, 'File path is empty');
    }
    final normalizedPath = _normalizeFilePath(filePath);
    final file = File(normalizedPath);
    bool exists = false;
    try {
      // ignore: avoid_slow_async_io
      exists = await file.exists();
    } catch (_) {
      exists = false;
    }
    if (!exists) {
      return SaveResult(false, 'File does not exist: $normalizedPath');
    }

    final (title, ext) = _splitFileName(
      fileName,
      fallbackPath: normalizedPath,
      defaultExt: 'bin',
    );

    final isImage = _imageExtensions.contains(ext);
    final isVideo = _videoExtensions.contains(ext);

    if (isImage || isVideo) {
      try {
        final res = await _hostChannel.invokeMethod<Object?>(
          'saveFileToGallery',
          <String, Object?>{
            'sourcePath': normalizedPath,
            'ext': ext,
            'title': title,
            'isVideo': isVideo,
          },
        );
        if (res is String && res.isNotEmpty) {
          return SaveResult(true, null, savedUri: res, savedUris: <String>[res]);
        }
        if (res == true) {
          return const SaveResult(true, null);
        }
        return const SaveResult(false, 'Save cancelled or failed');
      } on MissingPluginException {
        // Older host without zero-copy saveFileToGallery: fall through to legacy path.
      } on PlatformException catch (e) {
        if (isVideo &&
            !_isUserCancelled(e.message) &&
            !_isUserCancelled(e.code)) {
          // PhotoAccessHelper may reject non-MP4 containers (e.g. mkv/flv/ts/webm);
          // fall through to exportFileWithPicker.
        } else {
          return SaveResult(false, e.message ?? e.code);
        }
      } catch (e) {
        return SaveResult(false, e.toString());
      }
    }

    if (isImage) {
      try {
        final bytes = await file.readAsBytes();
        return await saveImage(
          bytes,
          fileName: '$title.$ext',
          albumPath: albumPath,
          androidRelativePath: androidRelativePath,
          skipIfExists: skipIfExists,
        );
      } catch (e) {
        return SaveResult(false, e.toString());
      }
    }

    final normalizedFileName = fileName.contains('.')
        ? fileName
        : '$title.$ext';
    try {
      final ok = await _invoke<bool>('exportFileWithPicker', <String, Object?>{
        'sourcePath': normalizedPath,
        'fileName': normalizedFileName,
        'suffix': '.$ext',
      });
      if (ok == true) {
        return const SaveResult(true, null);
      }
      return const SaveResult(false, 'Export cancelled or failed');
    } on PlatformException catch (e) {
      return SaveResult(false, e.message ?? e.code);
    } on MissingPluginException catch (e) {
      return SaveResult(false, e.message ?? 'Media export plugin unavailable');
    } catch (e) {
      return SaveResult(false, e.toString());
    }
  }

  static bool _isUserCancelled(String? message) {
    if (message == null) return false;
    final lower = message.toLowerCase();
    return lower.contains('cancel') ||
        message.contains('取消') ||
        message.contains('14000011');
  }

  /// Batch saves a list of local files via [saveFile].
  static Future<SaveResult> saveFiles(
    List<SaveFileData> files, {
    bool skipIfExists = false,
  }) async {
    if (files.isEmpty) {
      return const SaveResult(true, null);
    }
    final errors = <String>[];
    final savedUris = <String>[];
    for (final item in files) {
      final res = await saveFile(
        filePath: item.filePath,
        fileName: item.fileName,
        albumPath: item.albumPath,
        androidRelativePath: item.androidRelativePath,
        skipIfExists: skipIfExists,
      );
      if (res.isSuccess) {
        if (res.savedUri != null && res.savedUri!.isNotEmpty) {
          savedUris.add(res.savedUri!);
        } else if (res.savedUris.isNotEmpty) {
          savedUris.addAll(res.savedUris);
        }
      } else {
        errors.add(res.errorMessage ?? 'Failed to save ${item.fileName}');
        if (_isUserCancelled(res.errorMessage)) {
          break;
        }
      }
    }
    final lastSavedUri = savedUris.isEmpty ? null : savedUris.last;
    if (errors.isEmpty) {
      return SaveResult(
        true,
        null,
        savedUri: lastSavedUri,
        savedUris: savedUris,
      );
    }
    return SaveResult(
      false,
      errors.join('; '),
      savedUri: lastSavedUri,
      savedUris: savedUris,
    );
  }

  /// Batch saves a list of in-memory images via [saveImage].
  static Future<SaveResult> saveImages(
    List<SaveImageData> images, {
    bool skipIfExists = false,
  }) async {
    if (images.isEmpty) {
      return const SaveResult(true, null);
    }
    final errors = <String>[];
    for (final item in images) {
      final res = await saveImage(
        item.bytes,
        quality: item.quality,
        fileName: item.fileName,
        albumPath: item.albumPath,
        androidRelativePath: item.androidRelativePath,
        skipIfExists: skipIfExists,
      );
      if (!res.isSuccess) {
        errors.add(res.errorMessage ?? 'Failed to save ${item.fileName}');
        if (_isUserCancelled(res.errorMessage)) {
          break;
        }
      }
    }
    if (errors.isEmpty) {
      return const SaveResult(true, null);
    }
    return SaveResult(false, errors.join('; '));
  }
}
