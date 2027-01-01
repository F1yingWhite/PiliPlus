import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class RoomInfo {
  int? uid;
  String? title;
  String? cover;
  String? appBackground;
  int? areaId;
  int? parentAreaId;

  RoomInfo({
    this.uid,
    this.title,
    this.cover,
    this.appBackground,
    this.areaId,
    this.parentAreaId,
  });

  factory RoomInfo.fromJson(Map<String, dynamic> json) => RoomInfo(
    uid: safeToInt(json['uid']),
    title: safeToString(json['title']),
    cover: safeToString(json['cover']),
    appBackground: safeToString(json['app_background']),
    areaId: safeToInt(json['area_id']),
    parentAreaId: safeToInt(json['parent_area_id']),
  );
}
