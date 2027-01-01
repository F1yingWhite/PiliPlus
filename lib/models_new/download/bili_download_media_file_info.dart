import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

String? _safeString(dynamic value) => value is String ? value : null;

sealed class BiliDownloadMediaInfo {
  const BiliDownloadMediaInfo();

  Map<String, String> get httpHeader => {};

  Map<String, dynamic> toJson();
}

class Type1 extends BiliDownloadMediaInfo {
  final int availablePeriodMilli;
  final String description;
  final String format;
  final String? from;
  final bool intact;
  final bool isDownloaded;
  final bool isResolved;
  final String marlinToken;
  final bool needLogin;
  final bool needVip;
  final int parseTimestampMilli;
  final List<Type1PlayerCodecConfig> playerCodecConfigList;
  final int playerError;
  final int quality;
  final List<Type1Segment> segmentList;
  final int timeLength;
  final String? typeTag;
  final String? userAgent;
  final String? referer;
  final int videoCodecId;
  final bool videoProject;

  @override
  Map<String, String> get httpHeader => {
    if (referer?.isNotEmpty ?? false) 'referer': referer!,
    if (userAgent?.isNotEmpty ?? false) 'user-agent': userAgent!,
  };

  Type1({
    required this.availablePeriodMilli,
    required this.description,
    required this.format,
    this.from,
    required this.intact,
    required this.isDownloaded,
    required this.isResolved,
    required this.marlinToken,
    required this.needLogin,
    required this.needVip,
    required this.parseTimestampMilli,
    required this.playerCodecConfigList,
    required this.playerError,
    required this.quality,
    required this.segmentList,
    required this.timeLength,
    this.typeTag,
    this.userAgent,
    this.referer,
    required this.videoCodecId,
    required this.videoProject,
  });

  factory Type1.fromJson(Map<String, dynamic> json) => Type1(
    availablePeriodMilli: safeToInt(json['available_period_milli']) ?? 0,
    description: _safeString(json['description']) ?? '',
    format: _safeString(json['format']) ?? '',
    from: _safeString(json['from']),
    intact: safeToBool(json['intact']) ?? false,
    isDownloaded: safeToBool(json['is_downloaded']) ?? false,
    isResolved: safeToBool(json['is_resolved']) ?? false,
    marlinToken: _safeString(json['marlin_token']) ?? '',
    needLogin: safeToBool(json['need_login']) ?? false,
    needVip: safeToBool(json['need_vip']) ?? false,
    parseTimestampMilli: safeToInt(json['parse_timestamp_milli']) ?? 0,
    playerCodecConfigList: json['player_codec_config_list'] is List
        ? (json['player_codec_config_list'] as List<dynamic>)
              .whereType<Map<String, dynamic>>()
              .map(Type1PlayerCodecConfig.fromJson)
              .toList()
        : const [],
    playerError: safeToInt(json['player_error']) ?? 0,
    quality: safeToInt(json['quality']) ?? 0,
    segmentList: json['segment_list'] is List
        ? (json['segment_list'] as List<dynamic>)
              .whereType<Map<String, dynamic>>()
              .map(Type1Segment.fromJson)
              .toList()
        : const [],
    timeLength: safeToInt(json['time_length']) ?? 0,
    typeTag: _safeString(json['type_tag']),
    userAgent: _safeString(json['user_agent']),
    referer: _safeString(json['referer']),
    videoCodecId: safeToInt(json['video_codec_id']) ?? 0,
    videoProject: safeToBool(json['video_project']) ?? false,
  );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'available_period_milli': availablePeriodMilli,
    'description': description,
    'format': format,
    'from': ?from,
    'intact': intact,
    'is_downloaded': isDownloaded,
    'is_resolved': isResolved,
    'marlin_token': marlinToken,
    'need_login': needLogin,
    'need_vip': needVip,
    'parse_timestamp_milli': parseTimestampMilli,
    'player_codec_config_list': playerCodecConfigList
        .map((e) => e.toJson())
        .toList(),
    'player_error': playerError,
    'quality': quality,
    'segment_list': segmentList.map((e) => e.toJson()).toList(),
    'time_length': timeLength,
    'type_tag': ?typeTag,
    'user_agent': ?userAgent,
    'referer': ?referer,
    'video_codec_id': videoCodecId,
    'video_project': videoProject,
  };
}

class Type1PlayerCodecConfig {
  final String player;
  final bool useIjkMediaCodec;

  Type1PlayerCodecConfig({
    required this.player,
    required this.useIjkMediaCodec,
  });

  factory Type1PlayerCodecConfig.fromJson(Map<String, dynamic> json) =>
      Type1PlayerCodecConfig(
        player: _safeString(json['player']) ?? '',
        useIjkMediaCodec: safeToBool(json['use_ijk_media_codec']) ?? false,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'player': player,
    'use_ijk_media_codec': useIjkMediaCodec,
  };
}

class Type1Segment {
  final List<String> backupUrls;
  final int bytes;
  final int duration;
  final String md5;
  final String metaUrl;
  final int order;
  final String url;

  Type1Segment({
    required this.backupUrls,
    required this.bytes,
    this.duration = 0,
    required this.md5,
    required this.metaUrl,
    required this.order,
    required this.url,
  });

  factory Type1Segment.fromJson(Map<String, dynamic> json) => Type1Segment(
    backupUrls: json['backup_urls'] is List
        ? (json['backup_urls'] as List<dynamic>).whereType<String>().toList()
        : const [],
    bytes: safeToInt(json['bytes']) ?? 0,
    duration: safeToInt(json['duration']) ?? 0,
    md5: _safeString(json['md5']) ?? '',
    metaUrl: _safeString(json['meta_url']) ?? '',
    order: safeToInt(json['order']) ?? 0,
    url: _safeString(json['url']) ?? '',
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'backup_urls': backupUrls,
    'bytes': bytes,
    'duration': duration,
    'md5': md5,
    'meta_url': metaUrl,
    'order': order,
    'url': url,
  };
}

class Type2 extends BiliDownloadMediaInfo {
  final int duration;
  final List<Type2File> video;
  final List<Type2File>? audio;
  final String? userAgent;
  final String? referer;

  Type2({
    this.duration = 0,
    required this.video,
    this.audio,
    this.userAgent,
    this.referer,
  });

  @override
  Map<String, String> get httpHeader => {
    if (referer?.isNotEmpty ?? false) 'referer': referer!,
    if (userAgent?.isNotEmpty ?? false) 'user-agent': userAgent!,
  };

  factory Type2.fromJson(Map<String, dynamic> json) => Type2(
    duration: safeToInt(json['duration']) ?? 0,
    video: json['video'] is List
        ? (json['video'] as List<dynamic>)
              .whereType<Map<String, dynamic>>()
              .map(Type2File.fromJson)
              .toList()
        : const [],
    audio: json['audio'] is List
        ? (json['audio'] as List<dynamic>)
              .whereType<Map<String, dynamic>>()
              .map(Type2File.fromJson)
              .toList()
        : null,
    userAgent: _safeString(json['user_agent']),
    referer: _safeString(json['referer']),
  );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'duration': duration,
    'video': video.map((e) => e.toJson()).toList(),
    'audio': ?audio?.map((e) => e.toJson()).toList(),
    'user_agent': ?userAgent,
    'referer': ?referer,
  };
}

class Type2File {
  final int id;
  final String baseUrl;
  final List<String>? backupUrl;
  final int bandwidth;
  final int codecid;
  int size;
  final String md5;
  final bool noRexcode;
  final String frameRate;
  final int width;
  final int height;
  final int dashDrmType;

  Type2File({
    required this.id,
    required this.baseUrl,
    this.backupUrl,
    required this.bandwidth,
    required this.codecid,
    required this.size,
    required this.md5,
    required this.noRexcode,
    this.frameRate = '',
    this.width = 1,
    this.height = 1,
    this.dashDrmType = 0,
  });

  factory Type2File.fromJson(Map<String, dynamic> json) => Type2File(
    id: safeToInt(json['id']) ?? 0,
    baseUrl: _safeString(json['base_url']) ?? '',
    backupUrl: json['backup_url'] is List
        ? (json['backup_url'] as List<dynamic>).whereType<String>().toList()
        : null,
    bandwidth: safeToInt(json['bandwidth']) ?? 0,
    codecid: safeToInt(json['codecid']) ?? 0,
    size: safeToInt(json['size']) ?? 0,
    md5: _safeString(json['md5']) ?? '',
    noRexcode: safeToBool(json['no_rexcode']) ?? false,
    frameRate: _safeString(json['frame_rate']) ?? '',
    width: safeToInt(json['width']) ?? 1,
    height: safeToInt(json['height']) ?? 1,
    dashDrmType: safeToInt(json['dash_drm_type']) ?? 0,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'base_url': baseUrl,
    'backup_url': ?backupUrl,
    'bandwidth': bandwidth,
    'codecid': codecid,
    'size': size,
    'md5': md5,
    'no_rexcode': noRexcode,
    'frame_rate': frameRate,
    'width': width,
    'height': height,
    'dash_drm_type': dashDrmType,
  };
}

class None extends BiliDownloadMediaInfo {
  final String message;

  const None({
    required this.message,
  });

  @override
  Map<String, dynamic> toJson() {
    throw UnimplementedError();
  }
}
