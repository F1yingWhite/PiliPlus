import 'package:PiliPlus/models_new/live/live_feed_index/watched_show.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/anchor_info.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/room_info.dart';

class RoomInfoH5Data {
  RoomInfo? roomInfo;
  AnchorInfo? anchorInfo;
  WatchedShow? watchedShow;

  RoomInfoH5Data({
    this.roomInfo,
    this.anchorInfo,
    this.watchedShow,
  });

  factory RoomInfoH5Data.fromJson(Map<String, dynamic> json) => RoomInfoH5Data(
    roomInfo: json['room_info'] is Map<String, dynamic>
        ? RoomInfo.fromJson(json['room_info'] as Map<String, dynamic>)
        : null,
    anchorInfo: json['anchor_info'] is Map<String, dynamic>
        ? AnchorInfo.fromJson(json['anchor_info'] as Map<String, dynamic>)
        : null,
    watchedShow: json['watched_show'] is Map<String, dynamic>
        ? WatchedShow.fromJson(json['watched_show'] as Map<String, dynamic>)
        : null,
  );
}
