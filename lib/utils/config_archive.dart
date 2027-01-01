import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:isolate' show Isolate, TransferableTypedData;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/scale_app.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/pages/my_reply/view.dart';
import 'package:PiliPlus/pages/search/controller.dart';
import 'package:PiliPlus/pages/setting/pages/display_mode.dart'
    show DisplayModeHelper;
import 'package:PiliPlus/services/service_locator.dart'
    show videoPlayerServiceHandler;
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart' show AndroidHelper;
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/font_utils.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:get/get.dart';

typedef _ExportArchivePayload = ({
  Map<String, String> entries,
  String? fontPath,
  String fontFileName,
});

typedef _DecodedConfigArchive = ({
  Map<dynamic, dynamic> meta,
  Map<String, Object?> entries,
  Map<String, String> errors,
  Uint8List? fontBytes,
  bool hasFontFile,
});

TransferableTypedData _encodeConfigArchive(_ExportArchivePayload payload) {
  final archive = Archive();
  for (final entry in payload.entries.entries) {
    archive.addFile(ArchiveFile.string(entry.key, entry.value));
  }
  InputFileStream? fontStream;
  try {
    final fontPath = payload.fontPath;
    if (fontPath != null) {
      fontStream = InputFileStream(fontPath);
      archive.addFile(ArchiveFile.stream(payload.fontFileName, fontStream));
    }
    final bytes = ZipEncoder().encodeBytes(archive);
    return TransferableTypedData.fromList([bytes]);
  } finally {
    fontStream?.closeSync();
  }
}

_DecodedConfigArchive _decodeConfigArchive(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);

  // 校验 meta
  final metaFile = archive.find(ConfigArchive.metaFileName);
  if (metaFile == null) {
    throw UnsupportedError('不是有效的数据包（缺少 ${ConfigArchive.metaFileName}）');
  }
  final Object? meta;
  try {
    meta = jsonDecode(utf8.decode(metaFile.content));
  } finally {
    metaFile.closeSync();
  }
  if (meta is! Map || meta['type'] != ConfigArchive._type) {
    throw UnsupportedError('不是有效的数据包');
  }

  // 校验 formatVersion
  final format = ConfigArchive._parseFormat(meta['formatVersion']);
  if (format == null) {
    throw UnsupportedError('不是有效的数据包（缺少合法的 formatVersion）');
  }
  if (format.major > ConfigArchive._majorVersion) {
    throw UnsupportedError(
      '数据包格式过新（${format.toVersionString()}），请升级应用后再导入',
    );
  }

  var totalBytes = 0;
  final entries = <String, Object?>{};
  final errors = <String, String>{};

  const jsonFiles = <String>[
    ConfigArchive.settingFileName,
    ConfigArchive.accountFileName,
    ConfigArchive.blacklistFileName,
    ConfigArchive.replyFileName,
    ConfigArchive.searchFileName,
  ];
  for (final name in jsonFiles) {
    if (archive.find(name) case final file?) {
      totalBytes += file.size;
      if (totalBytes > ConfigArchive._maxTotalBytes) {
        file.closeSync();
        throw UnsupportedError('数据包过大');
      }
      try {
        entries[name] = jsonDecode(utf8.decode(file.content));
      } catch (e) {
        errors[name] = '$e';
      } finally {
        file.closeSync();
      }
    }
  }

  Uint8List? fontBytes;
  var hasFontFile = false;
  if (archive.find(ConfigArchive.fontFileName) case final file?) {
    hasFontFile = true;
    totalBytes += file.size;
    if (totalBytes > ConfigArchive._maxTotalBytes) {
      file.closeSync();
      throw UnsupportedError('数据包过大');
    }
    try {
      fontBytes = Uint8List.fromList(file.content);
    } catch (e) {
      errors[ConfigArchive.fontFileName] = '$e';
    } finally {
      file.closeSync();
    }
  }

  return (
    meta: meta,
    entries: entries,
    errors: errors,
    fontBytes: fontBytes,
    hasFontFile: hasFontFile,
  );
}

class ImportResult {
  const ImportResult({required this.applied, this.message});

  /// 是否已执行（false 表示取消）
  final bool applied;

  /// 附加提示，无则为 null
  final String? message;
}

abstract final class ConfigArchive {
  static const String metaFileName = 'meta.json';
  static const String settingFileName = 'setting.json';
  static const String accountFileName = 'account.json';
  static const String blacklistFileName = 'blacklist.json';
  static const String replyFileName = 'reply.json';
  static const String searchFileName = 'search.json';
  static const String fontFileName = FontUtils.kFontName;

  static const String _type = 'data_archive';

  /// 归档格式版本
  static const int _majorVersion = 0x0001;
  static const int _minorVersion = 0x0000;

  /// 搜索历史的存储 key
  static const String _searchCacheKey = 'cacheList';

  /// 解压后总大小上限
  static const int _maxTotalBytes = 64 * 1024 * 1024;

  static void syncAfterImport() {
    if (Platform.isAndroid) {
      AndroidHelper.updateDocProvider(Pref.enableDocProvider);
      unawaited(DisplayModeHelper.applySavedMode());
    }
    videoPlayerServiceHandler?.enableBackgroundPlay = Pref.enableBackgroundPlay;
    final binding = WidgetsBinding.instance;
    if (binding is ScaledWidgetsFlutterBinding) {
      binding.scaleFactor = Pref.uiScale;
    }
    GlobalData()
      ..imgQuality = Pref.picQuality
      ..dynamicsWaterfallFlow = Pref.dynamicsWaterfallFlow
      ..showMedal = Pref.showMedal
      ..refreshHorizontalScreen();
  }

  static Future<_ExportArchivePayload> _buildExportPayload() async {
    await Future.wait<Object?>([
      GStorage.ensureDeferredBoxes(),
      GStorage.ensureReplyBox(force: true),
    ]);
    final entries = <String, String>{
      settingFileName: GStorage.exportAllSettings(),
      accountFileName: _exportAccount(),
      blacklistFileName: _exportBlacklist(),
    };

    final reply = _exportReply();
    if (reply != null) {
      entries[replyFileName] = reply;
    }

    // ignore: avoid_slow_async_io
    final hasFont = await FontUtils.fontFile.exists();
    entries[searchFileName] = _exportSearch();
    entries[metaFileName] = _buildMeta(
      hasFont: hasFont,
      hasReply: reply != null,
    );

    return (
      entries: entries,
      fontPath: hasFont ? FontUtils.fontFile.path : null,
      fontFileName: fontFileName,
    );
  }

  static Future<Uint8List> exportBytes() async {
    final payload = await _buildExportPayload();
    final transferable = await Isolate.run(() => _encodeConfigArchive(payload));
    return transferable.materialize().asUint8List();
  }

  static Future<void> export(OutputStream stream) async {
    final bytes = await exportBytes();
    stream.writeBytes(bytes);
  }

  static Future<String?> import(
    Uint8List bytes, {
    required Future<bool> Function(String warning) onWarning,
  }) async {
    if (bytes.length > _maxTotalBytes) {
      throw UnsupportedError('数据包过大');
    }

    await GStorage.ensureDeferredBoxes();
    final decoded = await compute(_decodeConfigArchive, bytes);

    final warning = _warningOf(decoded.meta);
    if (warning != null && !await onWarning(warning)) {
      return null;
    }

    final sb = StringBuffer();

    Future<void> apply<T>(
      String name,
      FutureOr<void> Function(T) action,
    ) async {
      if (decoded.errors[name] case final err?) {
        sb.writeln('$name：$err');
        return;
      }
      if (decoded.entries.containsKey(name)) {
        try {
          await action(decoded.entries[name] as T);
        } catch (e) {
          sb.writeln('$name：$e');
        }
      }
    }

    await apply(settingFileName, _importSettings);
    await apply(accountFileName, Accounts.importJsonAccount);
    await apply(blacklistFileName, _importBlacklist);
    await apply(replyFileName, _importReply);
    await apply(searchFileName, _importSearch);

    if (decoded.hasFontFile) {
      final family = GStorage.setting.get(SettingBoxKey.appFont);
      if (family is String && family.contains('/')) {
        if (decoded.errors[fontFileName] case final err?) {
          sb.writeln('$fontFileName：$err');
        } else if (decoded.fontBytes case final fontBytes?) {
          try {
            await ui.loadFontFromList(fontBytes, fontFamily: family);
            await FontUtils.fontFile.writeAsBytes(fontBytes);
            FontUtils.appFont = (fontFamily: family, isCustom: true);
          } catch (e) {
            sb.writeln('$fontFileName：$e');
          }
        }
      } else {
        sb.writeln('$fontFileName：无法获取字体名');
      }
    }

    return sb.toString();
  }

  /// 生成合并警告
  static String? _warningOf(Map meta) {
    final warnings = StringBuffer();

    final format = _parseFormat(meta['formatVersion']);
    if (format != null &&
        format.major == _majorVersion &&
        format.minor > _minorVersion) {
      warnings.writeln('此数据包使用更新的归档格式（${format.toVersionString()}），部分数据可能无法识别');
    }

    final sourceApp = meta['appName'];
    if (sourceApp != Constants.appName) {
      warnings.writeln('此数据包来自「$sourceApp」，与当前应用不同，可能不完全兼容');
    }

    final packageCode = safeToInt(meta['versionCode']);
    if (packageCode != null && packageCode > BuildConfig.versionCode) {
      final versionName = meta['versionName'];
      warnings.writeln(
        '此数据包来自更新版本（v$versionName，构建号 $packageCode），'
        '当前应用较旧（v${BuildConfig.versionName}，构建号 ${BuildConfig.versionCode}），'
        '部分数据可能无法正确还原',
      );
    }
    return warnings.isEmpty ? null : warnings.toString();
  }

  /// 解析 [主, 次] 格式版本
  static VersionCode? _parseFormat(Object? value) {
    if (value is int) {
      return VersionCode(value);
    }
    return null;
  }

  static String _exportAccount() => jsonEncode(Accounts.account.toMap());

  static String _exportBlacklist() => jsonEncode(Pref.blackMids.toList());

  static String? _exportReply() {
    final box = GStorage.reply;
    if (box == null) return null;
    return jsonEncode(
      box.values.map((e) => ReplyInfo.fromBuffer(e).toProto3Json()).toList(),
    );
  }

  static String _exportSearch() {
    final list = GStorage.historyWord.get(_searchCacheKey);
    return jsonEncode(list ?? const <String>[]);
  }

  static String _buildMeta({required bool hasFont, required bool hasReply}) =>
      jsonEncode({
        'type': _type,
        'formatVersion': const VersionCode.fromMajorMinor(
          _majorVersion,
          _minorVersion,
        ),
        'appName': Constants.appName,
        'versionCode': BuildConfig.versionCode,
        'versionName': BuildConfig.versionName,
        'commitHash': BuildConfig.commitHash,
        'buildTime': BuildConfig.buildTime,
        'platform': DeviceUtils.platformName,
        'exportTime': DateTime.now().toIso8601String(),
        'files': [
          settingFileName,
          accountFileName,
          blacklistFileName,
          if (hasReply) replyFileName,
          searchFileName,
          if (hasFont) fontFileName,
        ],
      });

  static Future<void> _importSettings(Map<String, dynamic> data) async {
    // 先校验结构，避免 clear 后 putAll 失败导致旧设置丢失
    if (data[GStorage.setting.name] is! Map ||
        data[GStorage.video.name] is! Map) {
      throw ArgumentError('设置数据格式不正确');
    }
    await GStorage.importAllJsonSettings(data);
    syncAfterImport();
  }

  static void _importBlacklist(List<dynamic> list) {
    final newSet = Set<int>.from(list);
    // 就地覆盖，保持已有引用
    final set = GlobalData().blackMids
      ..clear()
      ..addAll(newSet);
    Pref.blackMids = set;
  }

  static Future<void> _importReply(List<dynamic> list) async {
    final entries = MyReply.json2ReplyProto(list);
    final box = await GStorage.ensureReplyBox(force: true);
    if (box == null) {
      throw StateError('无法打开历史评论存储');
    }
    final snapshot = Map<dynamic, Uint8List>.of(box.toMap());
    await box.clear();
    try {
      if (entries.isNotEmpty) {
        await box.putAll(entries);
      }
    } catch (_) {
      try {
        await box.clear();
        if (snapshot.isNotEmpty) {
          await box.putAll(snapshot);
        }
      } catch (_) {}
      rethrow;
    }
  }

  static Future<void> _importSearch(List<dynamic> list) async {
    final history = List<String>.from(list);
    await GStorage.historyWord.put(_searchCacheKey, history);
    // 同步刷新内存单例，避免被旧列表覆盖
    if (Get.isRegistered<BaseSearchController>()) {
      Get.find<BaseSearchController>().historyList.assignAll(history);
    }
  }
}

extension type VersionCode(int _version) {
  int get major => _version >>> 16;
  int get minor => _version & 0xFFFF;

  const VersionCode.fromMajorMinor(int major, int minor)
    : _version = (major << 16) | minor;

  String toVersionString() => '$major.$minor';
}
