import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class LiveFollowItem {
  int? roomid;
  String? uname;
  String? title;
  String? areaName;
  String? textSmall;
  String? roomCover;

  LiveFollowItem({
    this.roomid,
    this.uname,
    this.title,
    this.areaName,
    this.textSmall,
    this.roomCover,
  });

  factory LiveFollowItem.fromJson(Map<String, dynamic> json) => LiveFollowItem(
    roomid: safeToInt(json['roomid']),
    uname: safeToString(json['uname']),
    title: safeToString(json['title']),
    areaName: safeToString(json['area_name']),
    textSmall: safeToString(json['text_small']),
    roomCover: safeToString(json['room_cover']),
  );
}
