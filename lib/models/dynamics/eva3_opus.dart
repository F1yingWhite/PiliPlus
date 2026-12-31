import 'package:PiliPlus/utils/parse_int.dart';

class Eva3Opus {
  Eva3OpusInfo? info;

  Eva3Opus({this.info});

  factory Eva3Opus.fromJson(Map<String, dynamic> json) {
    final info = json['info'];
    return Eva3Opus(
      info: info is Map<String, dynamic> ? Eva3OpusInfo.fromJson(info) : null,
    );
  }
}

class Eva3OpusInfo {
  String? opusId;
  String? title;
  String? content;
  String? jumpUrl;
  String? authorName;
  String? view;
  String? reply;
  List<Eva3OpusPic>? pics;
  String? badge;
  String? cardType;

  Eva3OpusInfo({
    this.opusId,
    this.title,
    this.content,
    this.jumpUrl,
    this.authorName,
    this.view,
    this.reply,
    this.pics,
    this.badge,
    this.cardType,
  });

  factory Eva3OpusInfo.fromJson(Map<String, dynamic> json) {
    final pics = json['pics'];
    return Eva3OpusInfo(
      opusId: json['opus_id'] is String ? json['opus_id'] as String : null,
      title: json['title'] is String ? json['title'] as String : null,
      content: json['content'] is String ? json['content'] as String : null,
      jumpUrl: json['jump_url'] is String ? json['jump_url'] as String : null,
      authorName: json['author_name'] is String
          ? json['author_name'] as String
          : null,
      view: json['view'] is String ? json['view'] as String : null,
      reply: json['reply'] is String ? json['reply'] as String : null,
      pics: pics is List
          ? pics
                .whereType<Map<String, dynamic>>()
                .map(Eva3OpusPic.fromJson)
                .toList()
          : null,
      badge: json['badge'] is String ? json['badge'] as String : null,
      cardType: json['card_type'] is String
          ? json['card_type'] as String
          : null,
    );
  }
}

class Eva3OpusPic {
  String? src;
  String? width;
  String? height;
  double? size;
  String? srcDark;
  bool? isLivePhoto;
  String? liveVideoUrl;
  int? liveVideoSize;

  Eva3OpusPic({
    this.src,
    this.width,
    this.height,
    this.size,
    this.srcDark,
    this.isLivePhoto,
    this.liveVideoUrl,
    this.liveVideoSize,
  });

  factory Eva3OpusPic.fromJson(Map<String, dynamic> json) {
    final rawSize = json['size'];
    double? size;
    if (rawSize is num) {
      if (rawSize.isFinite) {
        size = rawSize.toDouble();
      }
    } else if (rawSize is String) {
      final parsed = double.tryParse(rawSize);
      if (parsed != null && parsed.isFinite) {
        size = parsed;
      }
    }
    return Eva3OpusPic(
      src: json['src'] is String ? json['src'] as String : null,
      width: json['width'] is String ? json['width'] as String : null,
      height: json['height'] is String ? json['height'] as String : null,
      size: size,
      srcDark: json['src_dark'] is String ? json['src_dark'] as String : null,
      isLivePhoto: json['is_live_photo'] is bool
          ? json['is_live_photo'] as bool
          : null,
      liveVideoUrl: json['live_video_url'] is String
          ? json['live_video_url'] as String
          : null,
      liveVideoSize: safeToInt(json['live_video_size']),
    );
  }
}
