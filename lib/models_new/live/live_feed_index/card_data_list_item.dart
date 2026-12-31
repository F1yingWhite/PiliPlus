import 'package:PiliPlus/models_new/live/live_feed_index/feedback.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/watched_show.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class CardLiveItem {
  final int? roomid;
  final int? uid;
  final String? uname;
  final String? face;
  final String? cover;
  final String? _systemCover;
  String? get systemCover => _systemCover ?? cover;
  final String? title;
  final String? areaName;
  final int? areaV2Id;
  final int? areaV2ParentId;
  final WatchedShow? watchedShow;
  final List<Feedback>? feedback;

  const CardLiveItem({
    this.roomid,
    this.uid,
    this.uname,
    this.face,
    this.cover,
    this._systemCover,
    this.title,
    this.areaName,
    this.areaV2Id,
    this.areaV2ParentId,
    this.watchedShow,
    this.feedback,
  });

  factory CardLiveItem.fromJson(Map<String, dynamic> json) {
    final systemCover = json['system_cover'];
    final watchedShow = json['watched_show'];
    final feedback = json['feedback'];
    return CardLiveItem(
      roomid: safeToInt(json['roomid']) ?? safeToInt(json['id']),
      uid: safeToInt(json['uid']),
      uname: json['uname'] is String ? json['uname'] as String : null,
      face: json['face'] is String ? json['face'] as String : null,
      cover: json['cover'] is String ? json['cover'] as String : null,
      systemCover: systemCover is String
          ? nonNullOrEmptyString(systemCover)
          : null,
      title: json['title'] is String ? json['title'] as String : null,
      areaName: json['area_name'] is String
          ? json['area_name'] as String
          : null,
      areaV2Id: safeToInt(json['area_v2_id']),
      areaV2ParentId: safeToInt(json['area_v2_parent_id']),
      watchedShow: watchedShow is Map<String, dynamic>
          ? WatchedShow.fromJson(watchedShow)
          : null,
      feedback: feedback is List
          ? feedback
                .whereType<Map<String, dynamic>>()
                .map(Feedback.fromJson)
                .toList()
          : null,
    );
  }
}
