import 'package:PiliPlus/models_new/live/live_medal_wall/medal_info.dart';
import 'package:PiliPlus/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MedalWallItem {
  MedalInfo? medalInfo;
  String? targetName;
  String? targetIcon;
  String? link;
  int? liveStatus;
  int? official;
  UinfoMedal? uinfoMedal;

  MedalWallItem({
    this.medalInfo,
    this.targetName,
    this.targetIcon,
    this.link,
    this.liveStatus,
    this.official,
    this.uinfoMedal,
  });

  factory MedalWallItem.fromJson(Map<String, dynamic> json) => MedalWallItem(
    medalInfo: json['medal_info'] is Map<String, dynamic>
        ? MedalInfo.fromJson(json['medal_info'] as Map<String, dynamic>)
        : null,
    targetName: json['target_name'] is String
        ? json['target_name'] as String
        : null,
    targetIcon: json['target_icon'] is String
        ? json['target_icon'] as String
        : null,
    link: json['link'] is String ? json['link'] as String : null,
    liveStatus: safeToInt(json['live_status']),
    official: safeToInt(json['official']),
    uinfoMedal: json['uinfo_medal'] is Map<String, dynamic>
        ? UinfoMedal.fromJson(json['uinfo_medal'] as Map<String, dynamic>)
        : null,
  );
}
