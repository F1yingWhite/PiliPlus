import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/utils/parse_int.dart';

abstract class BaseRcmdVideoItemModel extends BaseVideoItemModel {
  String? goto;
  String? uri;
  String? rcmdReason;

  // app推荐专属
  int? param;
  String? pgcBadge;
}

class RcmdVideoItemModel extends BaseRcmdVideoItemModel {
  RcmdVideoItemModel.fromJson(Map<String, dynamic> json) {
    aid = safeToInt(json["id"]);
    bvid = json["bvid"];
    cid = safeToInt(json["cid"]);
    goto = json["goto"];
    uri = json["uri"];
    cover = json["pic"];
    title = json["title"]?.toString() ?? '';
    duration = safeToInt(json["duration"]) ?? 0;
    pubdate = safeToInt(json["pubdate"]);
    owner = json["owner"] is Map<String, dynamic>
        ? Owner.fromJson(json["owner"] as Map<String, dynamic>)
        : Owner();
    stat = json["stat"] is Map<String, dynamic>
        ? Stat.fromJson(json["stat"] as Map<String, dynamic>)
        : Stat.fromJson(const {});
    isFollowed = json["is_followed"] == 1;
    // rcmdReason = json["rcmd_reason"] != null
    //     ? RcmdReason.fromJson(json["rcmd_reason"])
    //     : RcmdReason(content: '');
    final rcmdReasonJson = json["rcmd_reason"];
    rcmdReason = rcmdReasonJson is Map
        ? rcmdReasonJson['content'] as String?
        : null;
  }

  // @override
  // String? get desc => null;
}

// @HiveType(typeId: 2)
// class RcmdReason {
//   RcmdReason({
//     this.reasonType,
//     this.content,
//   });
// //   int? reasonType;
// //   String? content;
//
//   RcmdReason.fromJson(Map<String, dynamic> json) {
//     reasonType = json["reason_type"];
//     content = json["content"] ?? '';
//   }
// }
