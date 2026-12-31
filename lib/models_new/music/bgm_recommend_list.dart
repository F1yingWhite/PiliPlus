import 'package:PiliPlus/utils/parse_int.dart';

class BgmRecommend {
  BgmRecommend({
    required this.bvid,
    required this.cid,
    required this.cover,
    required this.title,
    required this.upNickName,
    required this.play,
    required this.danmu,
    required this.duration,
    required this.labelList,
  });

  final String? bvid;
  final int? cid;
  final String? cover;
  final String? title;
  final String? upNickName;
  final int? play;
  final int? danmu;
  final int? duration;
  final List<LabelList>? labelList;

  factory BgmRecommend.fromJson(Map<String, dynamic> json) {
    return BgmRecommend(
      bvid: json["bvid"] is String ? json["bvid"] as String : null,
      cid: safeToInt(json["cid"]),
      cover: json["cover"] is String ? json["cover"] as String : null,
      title: json["title"] is String ? json["title"] as String : null,
      upNickName: json["up_nick_name"] is String
          ? json["up_nick_name"] as String
          : null,
      play: safeToInt(json["play"]),
      danmu: safeToInt(json["danmu"]),
      duration: safeToInt(json["duration"]),
      labelList: json["label_list"] is List
          ? (json["label_list"] as List)
                .whereType<Map<String, dynamic>>()
                .map(LabelList.fromJson)
                .toList()
          : null,
    );
  }
}

class LabelList {
  LabelList({
    required this.name,
  });

  final String? name;

  factory LabelList.fromJson(Map<String, dynamic> json) {
    return LabelList(
      name: json["name"] is String ? json["name"] as String : null,
    );
  }
}
