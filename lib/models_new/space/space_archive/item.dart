import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/models_new/space/space_archive/badge.dart';
import 'package:PiliPlus/models_new/space/space_archive/history.dart';
import 'package:PiliPlus/models_new/space/space_archive/season.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceArchiveItem extends BaseSimpleVideoItemModel {
  String? uri;
  String? param;
  String? goto;
  String? length;
  bool? isSteins;
  bool? isCooperation;
  bool? isPgc;
  bool? isPugv;
  String? publishTimeText;
  List<Badge>? badges;
  SpaceArchiveSeason? season;
  History? history;
  String? styles;
  String? label;

  SpaceArchiveItem.fromJson(Map<String, dynamic> json) {
    title = json['title'] is String ? json['title'] as String : '';
    cover = json['cover'] is String ? json['cover'] as String : null;
    uri = json['uri'] is String ? json['uri'] as String : null;
    param = json['param'] is String ? json['param'] as String : null;
    goto = json['goto'] is String ? json['goto'] as String : null;
    length = json['length'] is String ? json['length'] as String : null;
    duration = safeToInt(json['duration']) ?? -1;
    isSteins = safeToBool(json['is_steins']);
    isCooperation = safeToBool(json['is_cooperation']);
    isPgc = safeToBool(json['is_pgc']);
    isPugv = safeToBool(json['is_pugv']);
    bvid = json['bvid'] is String ? json['bvid'] as String : null;
    cid = safeToInt(json['first_cid']);
    publishTimeText = json['publish_time_text'] is String
        ? json['publish_time_text'] as String
        : null;
    badges = json['badges'] is List
        ? (json['badges'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Badge.fromJson)
              .toList()
        : null;
    history = json['history'] is Map<String, dynamic>
        ? History.fromJson(json['history'] as Map<String, dynamic>)
        : null;
    season = json['season'] is Map<String, dynamic>
        ? SpaceArchiveSeason.fromJson(json['season'] as Map<String, dynamic>)
        : null;
    stat = PlayStat.fromJson(json);
    owner = Owner(
      mid: 0,
      name: json['author'] is String ? json['author'] as String : null,
    );
    styles = json['styles'] is String ? json['styles'] as String : null;
    label = json['label'] is String ? json['label'] as String : null;
  }
}
