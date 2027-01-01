import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class LiveSearchUserItemModel {
  String? face;
  String? name;
  int? liveStatus;
  String? areaName;
  int? fansNum;
  int? roomid;

  LiveSearchUserItemModel({
    this.face,
    this.name,
    this.liveStatus,
    this.areaName,
    this.fansNum,
    this.roomid,
  });

  factory LiveSearchUserItemModel.fromJson(Map<String, dynamic> json) =>
      LiveSearchUserItemModel(
        face: safeToString(json['face']),
        name: safeToString(json['name']),
        liveStatus: safeToInt(json['live_status']),
        areaName: safeToString(json['areaName']),
        fansNum: safeToInt(json['fansNum']),
        roomid: safeToInt(json['roomid']),
      );
}
