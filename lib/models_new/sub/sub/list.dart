import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/cnt_info.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SubItemModel {
  int? id;
  int? fid;
  int? mid;
  int? attr;
  String? title;
  String? cover;
  Owner? upper;
  int? coverType;
  String? intro;
  int? ctime;
  int? mtime;
  int? state;
  int? favState;
  int? mediaCount;
  int? viewCount;
  int? type;
  CntInfo? cntInfo;

  String get type2Label => switch (type) {
    11 => '收藏夹',
    21 => '合集',
    _ => '其它($type)',
  };

  SubItemModel({
    this.id,
    this.fid,
    this.mid,
    this.attr,
    this.title,
    this.cover,
    this.upper,
    this.coverType,
    this.intro,
    this.ctime,
    this.mtime,
    this.state,
    this.favState,
    this.mediaCount,
    this.viewCount,
    this.type,
    this.cntInfo,
  });

  factory SubItemModel.fromJson(Map<String, dynamic> json) {
    final upper = json['upper'];
    final cntInfo = json['cnt_info'];
    return SubItemModel(
      id: safeToInt(json['id']),
      fid: safeToInt(json['fid']),
      mid: safeToInt(json['mid']),
      attr: safeToInt(json['attr']),
      title: json['title'] is String ? json['title'] as String : null,
      cover: json['cover'] is String ? json['cover'] as String : null,
      upper: upper is Map<String, dynamic> ? Owner.fromJson(upper) : null,
      coverType: safeToInt(json['cover_type']),
      intro: json['intro'] is String ? json['intro'] as String : null,
      ctime: safeToInt(json['ctime']),
      mtime: safeToInt(json['mtime']),
      state: safeToInt(json['state']),
      favState: safeToInt(json['fav_state']),
      mediaCount: safeToInt(json['media_count']),
      viewCount: safeToInt(json['view_count']),
      type: safeToInt(json['type']),
      cntInfo: cntInfo is Map<String, dynamic>
          ? CntInfo.fromJson(cntInfo)
          : null,
    );
  }
}
