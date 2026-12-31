import 'package:PiliPlus/models_new/live/live_room_play_info/playurl_info.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class RoomPlayInfoData {
  int? roomId;
  int? shortId;
  int? uid;
  bool? isPortrait;
  int? liveStatus;
  int? liveTime;
  PlayurlInfo? playurlInfo;

  RoomPlayInfoData({
    this.roomId,
    this.shortId,
    this.uid,
    this.isPortrait,
    this.liveStatus,
    this.liveTime,
    this.playurlInfo,
  });

  factory RoomPlayInfoData.fromJson(Map<String, dynamic> json) =>
      RoomPlayInfoData(
        roomId: safeToInt(json['room_id']),
        shortId: safeToInt(json['short_id']),
        uid: safeToInt(json['uid']),
        isPortrait: json['is_portrait'] is String
            ? null
            : safeToBool(json['is_portrait']),
        liveStatus: safeToInt(json['live_status']),
        liveTime: safeToInt(json['live_time']),
        playurlInfo: json['playurl_info'] is Map<String, dynamic>
            ? PlayurlInfo.fromJson(
                json['playurl_info'] as Map<String, dynamic>,
              )
            : null,
      );
}
