import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class VListItemModel extends HorizontalVideoModel {
  VListItemModel.fromJson(Map<String, dynamic> json) {
    cover = json['pic'] is String ? json['pic'] as String : null;
    desc = json['description'] is String ? json['description'] as String : null;
    title = json['title'] is String ? json['title'] as String : '';
    pubdate = safeToInt(json['created']);
    final length = json['length'];
    if (length is num || length is String) {
      duration = DurationUtils.parseDuration(length);
    }
    aid = safeToInt(json['aid']);
    bvid = json['bvid'] is String ? json['bvid'] as String : null;
    stat = VListStat.fromJson(json);
    owner = VListOwner.fromJson(json);
    if (safeToInt(json['is_lesson_video']) == 1) {
      isPugv = true;
      badge = '课堂';
    } else if (json['is_charging_arc'] == true) {
      badge = '充电专属';
    } else if (safeToInt(json['is_union_video']) == 1) {
      badge = '合作';
    }
    seasonId = safeToInt(json['season_id']);
    redirectUrl = json['jump_url'] is String
        ? json['jump_url'] as String
        : null;
    final position = json['playback_position']; // percent
    if (position is num && position.isFinite) {
      if (position == 100) {
        progress = -1;
      } else if (duration > 0) {
        final value = (position / 100) * duration;
        if (value.isFinite) {
          progress = value.round();
        }
      }
    }
  }
}

class VListOwner extends BaseOwner {
  VListOwner.fromJson(Map<String, dynamic> json) {
    mid = safeToInt(json["mid"]);
    name = json["author"] is String ? json["author"] as String : null;
  }
}

class VListStat extends BaseStat {
  VListStat.fromJson(Map<String, dynamic> json) {
    view = safeToInt(json["play"]);
    danmu = safeToInt(json['video_review']);
  }
}
