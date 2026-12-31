class Eva3Video {
  Eva3VideoInfo? info;

  Eva3Video({this.info});

  factory Eva3Video.fromJson(Map<String, dynamic> json) {
    final info = json['info'];
    return Eva3Video(
      info: info is Map<String, dynamic> ? Eva3VideoInfo.fromJson(info) : null,
    );
  }
}

class Eva3VideoInfo {
  String? avid;
  String? cid;
  String? epid;
  String? bvid;
  String? cover;
  String? uri;
  String? jumpUrl;
  String? title;
  String? desc;
  List<StatInfo>? statInfos;
  VideoTs? videoTs;

  Eva3VideoInfo({
    this.avid,
    this.cid,
    this.epid,
    this.bvid,
    this.cover,
    this.uri,
    this.jumpUrl,
    this.title,
    this.desc,
    this.statInfos,
    this.videoTs,
  });

  factory Eva3VideoInfo.fromJson(Map<String, dynamic> json) {
    final statInfos = json['stat_infos'];
    final videoTs = json['video_ts'];
    return Eva3VideoInfo(
      avid: json['avid'] is String ? json['avid'] as String : null,
      cid: json['cid'] is String ? json['cid'] as String : null,
      epid: json['epid'] is String ? json['epid'] as String : null,
      bvid: json['bvid'] is String ? json['bvid'] as String : null,
      cover: json['cover'] is String ? json['cover'] as String : null,
      uri: json['uri'] is String ? json['uri'] as String : null,
      jumpUrl: json['jump_url'] is String ? json['jump_url'] as String : null,
      title: json['title'] is String ? json['title'] as String : null,
      desc: json['desc'] is String ? json['desc'] as String : null,
      statInfos: statInfos is List
          ? statInfos
                .whereType<Map<String, dynamic>>()
                .map(StatInfo.fromJson)
                .toList()
          : null,
      videoTs: videoTs is Map<String, dynamic>
          ? VideoTs.fromJson(videoTs)
          : null,
    );
  }
}

class StatInfo {
  String? text;

  StatInfo({this.text});

  factory StatInfo.fromJson(Map<String, dynamic> json) => StatInfo(
    text: json['text'] is String ? json['text'] as String : null,
  );
}

class VideoTs {
  String? durationText;

  VideoTs({
    this.durationText,
  });

  factory VideoTs.fromJson(Map<String, dynamic> json) => VideoTs(
    durationText: json['duration_text'] is String
        ? json['duration_text'] as String
        : null,
  );
}
