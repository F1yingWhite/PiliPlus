import 'package:PiliPlus/models_new/live/live_feed_index/watched_show.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class LiveSearchRoomItemModel {
  int? roomid;
  String? cover;
  String? title;
  String? name;
  String? face;
  WatchedShow? watchedShow;

  LiveSearchRoomItemModel({
    this.roomid,
    this.cover,
    this.title,
    this.name,
    this.face,
    this.watchedShow,
  });

  factory LiveSearchRoomItemModel.fromJson(Map<String, dynamic> json) =>
      LiveSearchRoomItemModel(
        roomid: safeToInt(json['roomid']),
        cover: json['cover'] is String ? json['cover'] as String : null,
        title: json['title'] is String ? json['title'] as String : null,
        name: json['name'] is String ? json['name'] as String : null,
        face: json['face'] is String ? json['face'] as String : null,
        watchedShow: json['watched_show'] is Map<String, dynamic>
            ? WatchedShow.fromJson(
                json['watched_show'] as Map<String, dynamic>,
              )
            : null,
      );
}
