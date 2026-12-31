import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/cnt_info.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/ogv.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/ugc.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class FavDetailItemModel with MultiSelectData {
  int? id;
  int? type;
  String? title;
  String? cover;
  String? intro;
  int? duration;
  Owner? upper;
  int? attr;
  CntInfo? cntInfo;
  int? favTime;
  String? bvid;
  Ogv? ogv;
  Ugc? ugc;

  FavDetailItemModel({
    this.id,
    this.type,
    this.title,
    this.cover,
    this.intro,
    this.duration,
    this.upper,
    this.attr,
    this.cntInfo,
    this.favTime,
    this.bvid,
    this.ogv,
    this.ugc,
  });

  factory FavDetailItemModel.fromJson(Map<String, dynamic> json) =>
      FavDetailItemModel(
        id: safeToInt(json['id']),
        type: safeToInt(json['type']),
        title: json['title'] is String ? json['title'] as String : null,
        cover: json['cover'] is String ? json['cover'] as String : null,
        intro: json['intro'] is String ? json['intro'] as String : null,
        duration: safeToInt(json['duration']),
        upper: json['upper'] is Map<String, dynamic>
            ? Owner.fromJson(json['upper'] as Map<String, dynamic>)
            : null,
        attr: safeToInt(json['attr']),
        cntInfo: json['cnt_info'] is Map<String, dynamic>
            ? CntInfo.fromJson(json['cnt_info'] as Map<String, dynamic>)
            : null,
        favTime: safeToInt(json['fav_time']),
        bvid: json['bvid'] is String
            ? json['bvid'] as String
            : (json['bv_id'] is String ? json['bv_id'] as String : null),
        ogv: json['ogv'] is Map<String, dynamic>
            ? Ogv.fromJson(json['ogv'] as Map<String, dynamic>)
            : null,
        ugc: json['ugc'] is Map<String, dynamic>
            ? Ugc.fromJson(json['ugc'] as Map<String, dynamic>)
            : null,
      );
}
