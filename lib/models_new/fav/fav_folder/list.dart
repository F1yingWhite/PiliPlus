import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class FavFolderInfo {
  int id;
  int? fid;
  int mid;
  int attr;
  String title;
  String cover;
  Owner? upper;
  String? intro;
  int? favState;
  int mediaCount;

  FavFolderInfo({
    this.id = 0,
    this.fid,
    this.mid = 0,
    this.attr = -1,
    this.title = '',
    this.cover = '',
    this.upper,
    this.intro,
    this.favState,
    this.mediaCount = 0,
  });

  factory FavFolderInfo.fromJson(Map<String, dynamic> json) {
    final upper = json['upper'];
    return FavFolderInfo(
      id: safeToInt(json['id']) ?? 0,
      fid: safeToInt(json['fid']),
      mid: safeToInt(json['mid']) ?? 0,
      attr: safeToInt(json['attr']) ?? 0,
      title: json['title'] is String ? json['title'] as String : '',
      cover: json['cover'] is String ? json['cover'] as String : '',
      upper: upper is Map<String, dynamic> ? Owner.fromJson(upper) : null,
      intro: json['intro'] is String ? json['intro'] as String : null,
      favState: safeToInt(json['fav_state']),
      mediaCount: safeToInt(json['media_count']) ?? 0,
    );
  }
}
