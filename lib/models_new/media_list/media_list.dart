import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/cnt_info.dart';
import 'package:PiliPlus/models_new/media_list/page.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MediaListItemModel extends BaseEpisodeItem {
  @override
  int? get id => aid;
  String? intro;
  CntInfo? cntInfo;
  int? duration;
  List<Page>? pages;
  int? type;
  Owner? upper;
  @override
  int? get cid => pages?.firstOrNull?.id;

  MediaListItemModel({
    super.aid,
    this.intro,
    this.cntInfo,
    super.cover,
    this.duration,
    this.pages,
    super.title,
    this.type,
    this.upper,
    super.bvid,
    super.badge,
    super.cid,
  });

  MediaListItemModel.fromJson(Map<String, dynamic> json) {
    aid = safeToInt(json['id']);
    intro = json['intro'] is String ? json['intro'] as String : null;
    cntInfo = json['cnt_info'] is Map<String, dynamic>
        ? CntInfo.fromJson(json['cnt_info'] as Map<String, dynamic>)
        : null;
    cover = json['cover'] is String ? json['cover'] as String : null;
    duration = safeToInt(json['duration']);
    pages = json['pages'] is List
        ? (json['pages'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Page.fromJson)
              .toList()
        : null;
    title = json['title'] is String ? json['title'] as String : null;
    type = safeToInt(json['type']);
    upper = json['upper'] is Map<String, dynamic>
        ? Owner.fromJson(json['upper'] as Map<String, dynamic>)
        : null;
    bvid = json['bv_id'] is String ? json['bv_id'] as String : null;
    final badgeMap = json['badge'];
    badge = badgeMap is Map<String, dynamic> && badgeMap['text'] is String
        ? badgeMap['text'] as String
        : null;
  }
}
