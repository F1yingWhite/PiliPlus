import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class RcmdVideoItemAppModel extends BaseRcmdVideoItemModel {
  int? get id => aid;
  String? talkBack;

  String? cardType;
  ThreePoint? threePoint;

  RcmdVideoItemAppModel.fromJson(Map<String, dynamic> json) {
    final playerArgs = json['player_args'] is Map
        ? json['player_args'] as Map
        : null;
    param = safeToInt(json['param']);
    aid = safeToInt(playerArgs?['aid']) ?? param;
    bvid =
        safeToString(json['bvid']) ??
        (aid != null ? IdUtils.av2bv(aid!) : null);
    cid = safeToInt(playerArgs?['cid']);
    cover = safeToString(json['cover']);
    stat = RcmdStat.fromJson(json);
    // 改用player_args中的duration作为原始数据（秒数）
    duration = safeToInt(playerArgs?['duration']) ?? 0;
    //duration = json['cover_right_text'];
    title = safeToString(json['title']) ?? '';
    goto = safeToString(json['card_goto']);
    owner = RcmdOwner.fromJson(json, goto);
    rcmdReason = safeToString(json['rcmd_reason']);
    if (rcmdReason == '竖屏') rcmdReason = null;
    //     json['bottom_rcmd_reason'] ??
    //     json['top_rcmd_reason'];
    if (rcmdReason != null && rcmdReason!.contains('赞')) {
      // 有时能在推荐原因里获得点赞数
      (stat as RcmdStat).like = NumUtils.parseNum(rcmdReason!);
    }
    // 由于app端api并不会直接返回与owner的关注状态
    // 所以借用推荐原因是否为“已关注”、“新关注”判别关注状态，从而与web端接口等效
    isFollowed = const {'已关注', '新关注'}.contains(rcmdReason);
    // 如果是，就无需再显示推荐原因，交由view统一处理即可
    if (isFollowed) rcmdReason = null;

    uri = safeToString(json['uri']);
    talkBack = safeToString(json['talk_back']);

    if (goto == 'bangumi') {
      pgcBadge = safeToString(json['cover_right_text']);
    }

    cardType = safeToString(json['card_type']);
    threePoint = json['three_point_v2'] is List
        ? ThreePoint.fromJson(json['three_point_v2'] as List)
        : null;
    desc = safeToString(json['desc']);
  }
}

class RcmdStat extends BaseStat {
  RcmdStat.fromJson(Map<String, dynamic> json) {
    view = NumUtils.parseNum(json["cover_left_text_1"]?.toString() ?? '');
    danmu = NumUtils.parseNum(json["cover_left_text_2"]?.toString() ?? '');
  }
}

class RcmdOwner extends BaseOwner {
  RcmdOwner.fromJson(Map<String, dynamic> json, String? goto) {
    final args = json['args'] is Map ? json['args'] as Map : null;
    final descButton = json['desc_button'] is Map
        ? json['desc_button'] as Map
        : null;
    name = goto == 'av'
        ? (safeToString(args?['up_name']) ?? '')
        : (safeToString(descButton?['text']) ?? '');
    mid = safeToInt(args?['up_id']) ?? 0;
  }
}

class ThreePoint {
  List<Reason>? dislikeReasons;
  List<Reason>? feedbacks;
  // int? watchLater;

  ThreePoint.fromJson(List json) {
    for (final elem in json) {
      if (elem is! Map) continue;
      switch (elem['type']) {
        // case 'watch_later':
        //   watchLater = 1;
        //   break;
        case 'feedback':
          feedbacks = elem['reasons'] is List
              ? (elem['reasons'] as List)
                    .whereType<Map<String, dynamic>>()
                    .map(Reason.fromJson)
                    .toList()
              : null;
          break;
        case 'dislike':
          dislikeReasons = elem['reasons'] is List
              ? (elem['reasons'] as List)
                    .whereType<Map<String, dynamic>>()
                    .map(Reason.fromJson)
                    .toList()
              : null;
          break;
      }
    }
  }
}

class Reason {
  int? id;
  String? name;
  String? toast;

  Reason.fromJson(Map<String, dynamic> json) {
    id = safeToInt(json['id']);
    name = safeToString(json['name']);
    toast = safeToString(json['toast']);
  }
}
