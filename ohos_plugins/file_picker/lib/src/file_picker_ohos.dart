import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/services.dart';

/// File filter categories matching `file_picker` 13.x API.
enum FileType { any, media, image, video, audio, custom }

/// Status events emitted while loading picked files (compatibility enum).
enum FilePickerStatus { picking, done }

/// Cross-platform representation of a selected file matching `file_picker` 13.x.
class PlatformFile {
  const PlatformFile({
    required this.name,
    required this.size,
    this.path,
    this.bytes,
    this.readStream,
    this.identifier,
  });

  /// File name including extension (e.g. `subtitle.srt`).
  final String name;

  /// File size in bytes.
  final int size;

  /// Local filesystem path if available.
  final String? path;

  /// In-memory file contents if already loaded.
  final Uint8List? bytes;

  /// Optional byte stream if provided by the platform.
  final Stream<List<int>>? readStream;

  /// Optional platform-specific URI or document identifier.
  final String? identifier;

  /// Lowercase file extension without leading dot, if any.
  String? get extension {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot >= name.length - 1) return null;
    return name.substring(dot + 1).toLowerCase();
  }

  /// Returns an [XFile] view backed by [path] or [bytes].
  XFile get xFile {
    final p = path;
    if (p != null && p.isNotEmpty) {
      return XFile(p, name: name, bytes: bytes, length: size);
    }
    return XFile.fromData(bytes ?? Uint8List(0), name: name, length: size);
  }

  /// Reads the complete file contents as [Uint8List].
  Future<Uint8List> readAsBytes() async {
    final cached = bytes;
    if (cached != null) return cached;
    final p = path;
    if (p != null && p.isNotEmpty) {
      return File(p).readAsBytes();
    }
    final stream = readStream;
    if (stream != null) {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in stream) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    }
    return Uint8List(0);
  }

  /// Reads the complete file contents as a UTF-8 string.
  Future<String> readAsString() => xFile.readAsString();

  @override
  String toString() =>
      'PlatformFile(name: $name, size: $size, path: $path, '
      'bytes: ${bytes?.length})';
}

/// HarmonyOS (OHOS) implementation of `file_picker` v13 static API backed by
/// `BiliMediaExportPlugin` (`com.piliplus.harmony/media_export`).
abstract final class FilePicker {
  static const MethodChannel _hostChannel = MethodChannel(
    'com.piliplus.harmony/media_export',
  );
  static const MethodChannel _nativeChannel = MethodChannel(
    'com.piliplus.harmony/native',
  );
  static final RegExp _suffixPattern = RegExp(r'^\.[a-z0-9]{1,12}$');
  static final RegExp _pathSeparatorPattern = RegExp(r'[/\\]');

  static Future<T?> _invoke<T>(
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

  static String _extractSuffix(String fileName, {String fallback = '.bin'}) {
    final dot = fileName.lastIndexOf('.');
    if (dot > 0 && dot < fileName.length - 1) {
      final raw = fileName.substring(dot).trim().toLowerCase();
      if (_suffixPattern.hasMatch(raw)) {
        return raw;
      }
    }
    return fallback;
  }

  static Uri? _parseUri(Object? raw, {String? fallbackFileName}) {
    if (raw is String && raw.isNotEmpty) {
      if (raw.startsWith('file://') || raw.contains('://')) {
        return Uri.tryParse(raw) ?? Uri.file(raw);
      }
      return Uri.file(raw);
    }
    if (raw == true &&
        fallbackFileName != null &&
        fallbackFileName.isNotEmpty) {
      return Uri.file(fallbackFileName);
    }
    return null;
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

  static Future<int> _safeFileLength(String path) async {
    try {
      // ignore: avoid_slow_async_io
      final stat = await File(path).stat();
      return stat.type == FileSystemEntityType.file && stat.size > 0
          ? stat.size
          : 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<PlatformFile?> _parsePlatformFile(Object? item) async {
    if (item is String && item.isNotEmpty) {
      final normalized = _normalizeFilePath(item);
      final name = _basename(normalized);
      final size = await _safeFileLength(normalized);
      return PlatformFile(
        name: name,
        size: size,
        path: normalized,
        identifier: item,
      );
    }
    if (item is Map<Object?, Object?>) {
      final rawPath = item['path']?.toString();
      final normalizedPath =
          rawPath != null ? _normalizeFilePath(rawPath) : null;
      final rawBytes = item['bytes'];
      final Uint8List? bytes = rawBytes is Uint8List
          ? rawBytes
          : (rawBytes is List<int> ? Uint8List.fromList(rawBytes) : null);
      final name =
          item['name']?.toString() ??
          (normalizedPath != null ? _basename(normalizedPath) : 'file');
      int size = (item['size'] as num?)?.toInt() ?? 0;
      if (size == 0) {
        if (bytes != null) {
          size = bytes.length;
        } else if (normalizedPath != null && normalizedPath.isNotEmpty) {
          size = await _safeFileLength(normalizedPath);
        }
      }
      return PlatformFile(
        name: name,
        size: size,
        path: normalizedPath,
        bytes: bytes,
        identifier: item['identifier']?.toString() ?? rawPath,
      );
    }
    return null;
  }

  static String _basename(String filePath) {
    final sep = filePath.lastIndexOf(_pathSeparatorPattern);
    if (sep >= 0 && sep < filePath.length - 1) {
      return filePath.substring(sep + 1);
    }
    return filePath;
  }

  /// Picks a single file. Returns `null` if cancelled or unsupported.
  static Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final files = await pickFiles(
      dialogTitle: dialogTitle,
      initialDirectory: initialDirectory,
      type: type,
      allowedExtensions: allowedExtensions,
      onFileLoading: onFileLoading,
      allowMultiple: false,
      compressionQuality: compressionQuality,
      withData: withData,
      withReadStream: withReadStream,
      lockParentWindow: lockParentWindow,
      readSequential: readSequential,
    );
    return files.isEmpty ? null : files.first;
  }

  /// Picks one or more files. Returns an empty list if cancelled or unsupported.
  static Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowMultiple = true,
    int compressionQuality = 0,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    onFileLoading?.call(FilePickerStatus.picking);
    try {
      final result = await _invoke<Object?>('pickFiles', <String, Object?>{
        'dialogTitle': dialogTitle,
        'initialDirectory': initialDirectory,
        'type': type.name,
        'allowedExtensions': allowedExtensions,
        'allowMultiple': allowMultiple,
        'withData': withData,
      });
      if (result == null) {
        return const <PlatformFile>[];
      }
      if (result is List<Object?>) {
        final parsed = <PlatformFile>[];
        for (final entry in result) {
          final file = await _parsePlatformFile(entry);
          if (file != null) {
            parsed.add(file);
          }
        }
        return parsed;
      }
      final single = await _parsePlatformFile(result);
      return single == null ? const <PlatformFile>[] : <PlatformFile>[single];
    } finally {
      onFileLoading?.call(FilePickerStatus.done);
    }
  }

  static Uri? _normalizeFileUri(Uri? uri) {
    if (uri == null) return null;
    if (uri.scheme == 'file' &&
        uri.authority.isNotEmpty &&
        uri.path.isNotEmpty) {
      String decodedPath;
      try {
        decodedPath = Uri.decodeComponent(uri.path);
      } catch (_) {
        decodedPath = uri.path;
      }
      return Uri.file(decodedPath);
    }
    return uri;
  }

  /// Picks a directory via the host picker. Returns `null` if cancelled or
  /// unsupported on the current HarmonyOS host.
  static Future<Uri?> pickDirectory({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
  }) async {
    final result = await _invoke<Object?>('pickDirectory', <String, Object?>{
      'dialogTitle': dialogTitle,
      'initialDirectory': initialDirectory,
    });
    return _normalizeFileUri(_parseUri(result));
  }

  /// Opens HarmonyOS `DocumentViewPicker` via `BiliMediaExportPlugin`
  /// (`saveBytesWithPicker`) to save [bytes] under [fileName].
  ///
  /// Returns a [Uri] on success or `null` if cancelled / failed.
  static Future<Uri?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    final safeName = (fileName != null && fileName.trim().isNotEmpty)
        ? fileName.trim()
        : 'export.bin';
    final suffix = _extractSuffix(safeName);
    final result = await _invoke<Object?>(
      'saveBytesWithPicker',
      <String, Object?>{
        'bytes': bytes ?? Uint8List(0),
        'fileName': safeName,
        'suffix': suffix,
      },
    );
    return _normalizeFileUri(_parseUri(result, fallbackFileName: safeName));
  }

  /// Clears any cached temporary picker files (no-op on OHOS).
  static Future<bool?> clearTemporaryFiles() async => true;
}
