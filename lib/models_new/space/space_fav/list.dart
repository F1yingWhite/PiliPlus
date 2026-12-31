import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/sub/sub/list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceFavItemModel extends SubItemModel {
  int? mediaId;
  int? count;
  int? isPublic;

  SpaceFavItemModel({
    super.id,
    this.mediaId,
    this.count,
    this.isPublic,
    super.fid,
    super.mid,
    super.attr,
    super.title,
    super.cover,
    super.upper,
    super.coverType,
    super.intro,
    super.ctime,
    super.mtime,
    super.state,
    super.favState,
    super.mediaCount,
    super.viewCount,
    super.type,
  });

  factory SpaceFavItemModel.fromJson(Map<String, dynamic> json) =>
      SpaceFavItemModel(
        id: safeToInt(json['id']),
        mediaId: safeToInt(json['media_id']),
        count: safeToInt(json['count']),
        isPublic: safeToInt(json['is_public']),
        fid: safeToInt(json['fid']),
        mid: safeToInt(json['mid']),
        attr: safeToInt(json['attr']),
        title: json['title'] is String ? json['title'] as String : null,
        cover: json['cover'] is String ? json['cover'] as String : null,
        upper: json['upper'] is Map<String, dynamic>
            ? Owner.fromJson(json['upper'] as Map<String, dynamic>)
            : null,
        coverType: safeToInt(json['cover_type']),
        intro: json['intro'] is String ? json['intro'] as String : null,
        ctime: safeToInt(json['ctime']),
        mtime: safeToInt(json['mtime']),
        state: safeToInt(json['state']),
        favState: safeToInt(json['fav_state']),
        mediaCount: safeToInt(json['media_count']),
        viewCount: safeToInt(json['view_count']),
        type: safeToInt(json['type']),
      );
}
