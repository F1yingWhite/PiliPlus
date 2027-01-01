import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

// 稍后再看, 排行榜等网页返回也使用该类
class HotVideoItemModel extends HorizontalVideoModel with MultiSelectData {
  int? videos;
  int? tid;
  String? tname;
  int? copyright;
  int? ctime;
  int? state;
  String? firstFrame;
  String? pubLocation;

  HotVideoItemModel.fromJson(Map<String, dynamic> json) {
    aid = safeToInt(json["aid"]);
    cid = safeToInt(json["cid"]);
    bvid = safeToString(json["bvid"]);
    videos = safeToInt(json["videos"]);
    tid = safeToInt(json["tid"]);
    tname = safeToString(json["tname"]);
    copyright = safeToInt(json["copyright"]);
    cover = safeToString(json["pic"]);
    title = safeToString(json["title"]) ?? '';
    pubdate = safeToInt(json["pubdate"]);
    ctime = safeToInt(json["ctime"]);
    desc = safeToString(json["desc"]);
    state = safeToInt(json["state"]);
    duration = safeToInt(json["duration"]) ?? 0;
    owner = json["owner"] is Map<String, dynamic>
        ? Owner.fromJson(json["owner"] as Map<String, dynamic>)
        : Owner();
    stat = json['stat'] is Map<String, dynamic>
        ? HotStat.fromJson(json['stat'] as Map<String, dynamic>)
        : HotStat.fromJson(const {});
    dimension = json['dimension'] is Map<String, dynamic>
        ? Dimension.fromJson(json['dimension'] as Map<String, dynamic>)
        : null;
    firstFrame = safeToString(json["first_frame"]);
    pubLocation = safeToString(json["pub_location"]);
    redirectUrl = safeToString(json['redirect_url']);
    progress = safeToNum(json['progress']);
    final chargingPay = json['charging_pay'];
    final rights = json['rights'];
    if (chargingPay is Map && chargingPay['level'] != null) {
      badge = '充电专属';
    } else if (rights is Map && rights['is_cooperation'] == 1) {
      badge = '合作';
    } else {
      badge = safeToString(json['pgc_label']);
    }
  }
}

class HotStat extends Stat {
  int? reply;
  int? favorite;
  num? coin;
  int? share;
  int? nowRank;
  int? hisRank;
  int? dislike;
  int? vt;
  int? vv;

  HotStat.fromJson(Map<String, dynamic> json) : super.fromJson(json) {
    reply = safeToInt(json["reply"]);
    favorite = safeToInt(json["favorite"]);
    coin = safeToNum(json['coin']);
    share = safeToInt(json["share"]);
    nowRank = safeToInt(json["now_rank"]);
    hisRank = safeToInt(json['his_rank']);
    dislike = safeToInt(json["dislike"]);
    vt = safeToInt(json['vt']);
    vv = safeToInt(json['vv']);
  }
}

// class RcmdReason {
//   RcmdReason({
//     this.rcornerMark,
//     this.content,
//   });

//   int? rcornerMark;
//   String? content = '';

//   RcmdReason.fromJson(Map<String, dynamic> json) {
//     rcornerMark = json["corner_mark"];
//     content = json["content"] ?? '';
//   }
// }
