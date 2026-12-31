import 'dart:math' show max, min;

import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

class PlayUrlModel {
  PlayUrlModel({
    this.from,
    this.result,
    this.message,
    this.quality,
    this.format,
    this.timeLength,
    this.acceptFormat,
    this.acceptDesc,
    this.acceptQuality,
    this.videoCodecid,
    this.seekParam,
    this.seekType,
    this.dash,
    this.supportFormats,
    this._lastPlayTime = 0,
    this.lastPlayCid,
  });

  String? from;
  String? result;
  String? message;
  int? quality;
  String? format;
  int? timeLength;
  String? acceptFormat;
  List<dynamic>? acceptDesc;
  List<int>? acceptQuality;
  int? videoCodecid;
  String? seekParam;
  String? seekType;
  Dash? dash;
  List<Durl>? durl;
  List<FormatItem>? supportFormats;
  Volume? volume;

  late int _lastPlayTime;
  int get lastPlayTime => _lastPlayTime;
  set lastPlayTime(int? value) {
    if (value != null && value > 0) {
      _lastPlayTime = value;
    } else {
      _lastPlayTime = 0;
    }
  }

  int? lastPlayCid;
  String? curLanguage;
  Language? language;
  List<SegmentItemModel>? clipInfoList;

  @pragma('vm:notify-debugger-on-exception')
  int get missingVideoQualityBelowHighest {
    int best = -1;
    try {
      final video = dash!.video!;
      final available = video.availableVideoQualities;
      final highest = video.first.id;

      for (final item in supportFormats!) {
        final quality = item.quality;
        if (quality != null &&
            best < quality &&
            quality < highest &&
            !available.contains(quality)) {
          best = quality;
        }
      }
    } catch (_) {}
    return best;
  }

  PlayUrlModel.fromJson(Map<String, dynamic> json) {
    from = json['from'] is String ? json['from'] as String : null;
    result = json['result'] is String ? json['result'] as String : null;
    message = json['message'] is String ? json['message'] as String : null;
    quality = safeToInt(json['quality']);
    format = json['format'] is String ? json['format'] as String : null;
    timeLength = safeToInt(json['timelength']);
    acceptFormat = json['accept_format'] is String
        ? json['accept_format'] as String
        : null;
    acceptDesc = json['accept_description'] is List
        ? json['accept_description'] as List
        : null;
    acceptQuality = json['accept_quality'] is List
        ? (json['accept_quality'] as List)
              .whereType<num>()
              .where((e) => e.isFinite)
              .map((e) => e.toInt())
              .toList()
        : null;
    videoCodecid = safeToInt(json['video_codecid']);
    seekParam = json['seek_param'] is String
        ? json['seek_param'] as String
        : null;
    seekType = json['seek_type'] is String ? json['seek_type'] as String : null;
    supportFormats = json['support_formats'] is List
        ? (json['support_formats'] as List)
              .whereType<Map<String, dynamic>>()
              .map<FormatItem>(FormatItem.fromJson)
              .toList()
        : null;
    dash = json['dash'] is Map<String, dynamic>
        ? Dash.fromJson(json['dash'] as Map<String, dynamic>, supportFormats)
        : null;
    durl = json['durl'] is List
        ? (json['durl'] as List)
              .whereType<Map<String, dynamic>>()
              .map<Durl>(Durl.fromJson)
              .toList()
        : null;
    volume = json['volume'] is Map<String, dynamic>
        ? Volume.fromJson(json['volume'] as Map<String, dynamic>)
        : null;
    lastPlayTime = safeToInt(json['last_play_time']);
    lastPlayCid = safeToInt(json['last_play_cid']);
    curLanguage = json['cur_language'] is String
        ? json['cur_language'] as String
        : null;
    language = json['language'] is Map<String, dynamic>
        ? Language.fromJson(json['language'] as Map<String, dynamic>)
        : null;
    // debug
    // final clipInfoList = [
    //   {
    //     "start": 0,
    //     "end": 150,
    //     "clipType": "CLIP_TYPE_OP",
    //   },
    //   {
    //     "start": timeLength! ~/ 1000 - 150,
    //     "end": timeLength! ~/ 1000,
    //     "clipType": "CLIP_TYPE_ED",
    //   },
    // ];
    try {
      final clipInfoList = json['clip_info_list'];
      if (clipInfoList is List && clipInfoList.isNotEmpty) {
        this.clipInfoList = clipInfoList
            .whereType<Map<String, dynamic>>()
            .map((e) => SegmentItemModel.fromPgcJson(e, timeLength))
            .toList();
      }
    } catch (_) {
      if (kDebugMode) rethrow;
    }
  }
}

class Language {
  Language({
    this.support,
    this.items,
  });

  bool? support;
  List<LanguageItem>? items;

  Language.fromJson(Map<String, dynamic> json) {
    support = safeToBool(json['support']);
    items = json['items'] is List
        ? ((json['items'] as List)
                .whereType<Map<String, dynamic>>()
                .map(LanguageItem.fromJson)
                .toList()
              ..sort(_sort))
        : null;
  }
}

int _sort(LanguageItem a, LanguageItem b) {
  final aHasZh = a.lang?.contains('zh') ?? false;
  final bHasZh = b.lang?.contains('zh') ?? false;
  if (aHasZh != bHasZh) return aHasZh ? -1 : 1;
  if (a.isAi != b.isAi) return a.isAi ? 1 : -1;
  return 0;
}

class LanguageItem {
  LanguageItem({
    this.lang,
    this.title,
    this.subtitleLang,
  });

  String? lang;
  String? title;
  String? subtitleLang;
  bool isAi = false;

  LanguageItem.fromJson(Map<String, dynamic> json) {
    lang = json['lang'] is String ? json['lang'] as String : null;
    isAi = safeToInt(json['production_type']) == 2;
    title = '${json['title']}${isAi ? '（AI）' : ''}';
    subtitleLang = json['subtitle_lang'] is String
        ? json['subtitle_lang'] as String
        : null;
  }
}

class Dash {
  Dash({
    this.duration,
    this.minBufferTime,
    this.video,
    this.audio,
  });

  int? duration;
  double? minBufferTime;
  List<VideoItem>? video;
  List<AudioItem>? audio;

  Dash.fromJson(Map<String, dynamic> json, List<FormatItem>? supportFormats) {
    duration = safeToInt(json['duration']);
    final rawMinBufferTime = json['minBufferTime'];
    minBufferTime = rawMinBufferTime is num && rawMinBufferTime.isFinite
        ? rawMinBufferTime.toDouble()
        : null;
    video = json['video'] is List
        ? (json['video'] as List)
              .whereType<Map<String, dynamic>>()
              .map<VideoItem>((e) => VideoItem.fromJson(e, supportFormats))
              .toList()
        : null;
    final audio = [
      if (json['flac'] case {'audio': final Map<String, dynamic> flac})
        AudioItem.fromJson(flac),
      if (json['dolby'] case {'audio': final List list})
        ...list.whereType<Map<String, dynamic>>().map(AudioItem.fromJson),
      if (json['audio'] case final List list)
        ...list.whereType<Map<String, dynamic>>().map(AudioItem.fromJson),
    ];
    this.audio = audio.isEmpty ? null : audio;
  }
}

class Durl {
  int? order;
  int? length;
  int? size;
  String? ahead;
  String? vhead;
  String? url;
  List<String>? backupUrl;

  Durl({
    this.order,
    this.length,
    this.size,
    this.ahead,
    this.vhead,
    this.url,
    this.backupUrl,
  });

  factory Durl.fromJson(Map<String, dynamic> json) {
    return Durl(
      order: safeToInt(json['order']),
      length: safeToInt(json['length']),
      size: safeToInt(json['size']),
      ahead: json['ahead'] is String ? json['ahead'] as String : null,
      vhead: json['vhead'] is String ? json['vhead'] as String : null,
      url: json['url'] is String ? json['url'] as String : null,
      backupUrl: json['backup_url'] is List
          ? (json['backup_url'] as List).fromCast<String>()
          : null,
    );
  }

  Iterable<String> get playUrls sync* {
    if (url?.isNotEmpty == true) yield url!;
    if (backupUrl?.isNotEmpty == true) yield* backupUrl!;
  }
}

abstract class BaseItem {
  late int id;
  String? baseUrl;
  List<String>? backupUrl;
  int? bandWidth;
  String? mimeType;
  String? codecs;
  int? width;
  int? height;
  String? frameRate;
  String? sar;
  int? startWithSap;
  Map? segmentBase;
  int? codecid;

  BaseItem({
    required this.id,
    this.baseUrl,
    this.backupUrl,
    this.bandWidth,
    this.mimeType,
    this.codecs,
    this.width,
    this.height,
    this.frameRate,
    this.sar,
    this.startWithSap,
    this.segmentBase,
    this.codecid,
  });

  BaseItem.fromJson(Map<String, dynamic> json) {
    id = safeToInt(json['id']) ?? 0;
    baseUrl = json['baseUrl'] is String
        ? json['baseUrl'] as String
        : (json['base_url'] is String ? json['base_url'] as String : null);
    final rawBackupUrl = json['backupUrl'] is List
        ? json['backupUrl'] as List
        : (json['backup_url'] is List ? json['backup_url'] as List : null);
    backupUrl = rawBackupUrl?.fromCast<String>();
    bandWidth = safeToInt(json['bandWidth']) ?? safeToInt(json['bandwidth']);
    mimeType = json['mime_type'] is String ? json['mime_type'] as String : null;
    codecs = json['codecs'] is String ? json['codecs'] as String : null;
    width = safeToInt(json['width']);
    height = safeToInt(json['height']);
    frameRate = json['frameRate'] is String
        ? json['frameRate'] as String
        : (json['frame_rate'] is String ? json['frame_rate'] as String : null);
    sar = json['sar'] is String ? json['sar'] as String : null;
    startWithSap =
        safeToInt(json['startWithSap']) ?? safeToInt(json['start_with_sap']);
    segmentBase = json['segmentBase'] is Map
        ? json['segmentBase'] as Map
        : (json['segment_base'] is Map ? json['segment_base'] as Map : null);
    codecid = safeToInt(json['codecid']);
  }

  Iterable<String> get playUrls sync* {
    if (baseUrl?.isNotEmpty == true) yield baseUrl!;
    if (backupUrl?.isNotEmpty == true) yield* backupUrl!;
  }
}

class VideoItem extends BaseItem {
  late VideoQuality quality;

  VideoItem({
    required super.id,
    super.baseUrl,
    super.backupUrl,
    super.bandWidth,
    super.mimeType,
    super.codecs,
    super.width,
    super.height,
    super.frameRate,
    super.sar,
    super.startWithSap,
    super.segmentBase,
    super.codecid,
    required this.quality,
  });

  VideoItem.fromJson(super.json, List<FormatItem>? formats) : super.fromJson() {
    quality = VideoQuality.fromFormat(id, formats);
  }
}

class AudioItem extends BaseItem {
  late String quality;

  AudioItem.fromJson(super.json) : super.fromJson() {
    quality = AudioQuality.fromCode(id).desc;
  }
}

extension BaseItemExt<T extends BaseItem> on List<T> {
  void merge(List<T>? other) {
    if (other == null) return;
    final keys = {for (final item in this) (item.id, item.codecid)};
    for (final item in other) {
      if (keys.add((item.id, item.codecid))) {
        add(item);
      }
    }
    sort((a, b) => b.id.compareTo(a.id));
  }

  Set<int> get availableVideoQualities => map((i) => i.id).toSet();
}

class FormatItem {
  FormatItem({
    this.quality,
    this.format,
    this.newDesc,
    this.displayDesc,
    this.codecs,
  });

  int? quality;
  String? format;
  String? newDesc;
  String? displayDesc;
  List<String>? codecs;

  FormatItem.fromJson(Map<String, dynamic> json) {
    quality = safeToInt(json['quality']);
    format = json['format'] is String ? json['format'] as String : null;
    newDesc = json['new_description'] is String
        ? json['new_description'] as String
        : null;
    displayDesc = json['display_desc'] is String
        ? json['display_desc'] as String
        : null;
    codecs = json['codecs'] is List
        ? (json['codecs'] as List).fromCast<String>()
        : null;
  }
}

class Volume {
  Volume({
    required this.measuredI,
    required this.measuredLra,
    required this.measuredTp,
    required this.measuredThreshold,
    required this.targetOffset,
    required this.targetI,
    required this.targetTp,
    // required this.multiSceneArgs,
  });

  final num measuredI;
  final num measuredLra;
  final num measuredTp;
  final num measuredThreshold;
  final num targetOffset;
  final num targetI;
  final num targetTp;

  // final MultiSceneArgs? multiSceneArgs;

  // FFmpeg loudnorm 滤镜的标准有效范围（https://ffmpeg.org/ffmpeg-filters.html#loudnorm）
  static const double minTpValue = -9.0;
  static const double maxTpValue = 0.0;

  static num _safeNum(dynamic value) =>
      value is num && value.isFinite ? value : 0;

  factory Volume.fromJson(Map<String, dynamic> json) {
    return Volume(
      measuredI: _safeNum(json["measured_i"]),
      measuredLra: _safeNum(json["measured_lra"]),
      measuredTp: _safeNum(json["measured_tp"]),
      measuredThreshold: _safeNum(json["measured_threshold"]),
      targetOffset: _safeNum(json["target_offset"]),
      targetI: _safeNum(json["target_i"]),
      targetTp: _safeNum(json["target_tp"]),
      // multiSceneArgs: json["multi_scene_args"] == null ? null : MultiSceneArgs.fromJson(json["multi_scene_args"]),
    );
  }

  Map<String, dynamic> toJson() => {
    'measured_i': measuredI,
    'measured_lra': measuredLra,
    'measured_tp': measuredTp,
    'measured_threshold': measuredThreshold,
    'target_offset': targetOffset,
    'target_i': targetI,
    'target_tp': targetTp,
  };

  static Volume? fromCache(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    try {
      return .fromJson(json);
    } catch (_) {}
    return null;
  }

  String format(Map<String, num> config) {
    final lra = max(config['lra'] ?? 11, measuredLra);
    num i = config['i'] ?? targetI;
    final tp = min(
      config['tp'] ?? targetTp,
      measuredTp,
    ).clamp(minTpValue, maxTpValue);
    final offset = config['offset'] ?? targetOffset;
    num measuredI = this.measuredI;
    if (measuredI > 0) {
      i -= measuredI;
      measuredI = 0;
    }
    num measuredThreshold = this.measuredThreshold;
    if (measuredThreshold > 0) {
      measuredThreshold = 0;
    }

    return 'LRA=$lra:I=$i:TP=$tp:offset=$offset:linear=true:measured_I=$measuredI:measured_LRA=$measuredLra:measured_TP=$measuredTp:measured_thresh=$measuredThreshold';
  }

  bool get isNotEmpty =>
      measuredI != 0 ||
      measuredLra != 0 ||
      measuredTp != 0 ||
      measuredThreshold != 0;
}
