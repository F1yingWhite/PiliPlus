import 'package:PiliPlus/models_new/fav/fav_detail/cnt_info.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SubDetailItemModel {
  int? id;
  String? title;
  String? cover;
  int? duration;
  int? pubtime;
  String? bvid;
  CntInfo? cntInfo;

  SubDetailItemModel({
    this.id,
    this.title,
    this.cover,
    this.duration,
    this.pubtime,
    this.bvid,
    this.cntInfo,
  });

  factory SubDetailItemModel.fromJson(Map<String, dynamic> json) =>
      SubDetailItemModel(
        id: safeToInt(json['id']),
        title: json['title'] is String ? json['title'] as String : null,
        cover: json['cover'] is String ? json['cover'] as String : null,
        duration: safeToInt(json['duration']),
        pubtime: safeToInt(json['pubtime']),
        bvid: json['bvid'] is String ? json['bvid'] as String : null,
        cntInfo: json['cnt_info'] is Map<String, dynamic>
            ? CntInfo.fromJson(json['cnt_info'] as Map<String, dynamic>)
            : null,
      );
}
