import 'package:PiliPlus/models_new/live/live_follow/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class LiveFollowData {
  String? title;
  int? pageSize;
  int? totalPage;
  List<LiveFollowItem>? list;
  int? count;
  int? liveCount;

  LiveFollowData({
    this.title,
    this.pageSize,
    this.totalPage,
    this.list,
    this.count,
    this.liveCount,
  });

  LiveFollowData.fromJson(Map<String, dynamic> json) {
    title = json['title'] is String ? json['title'] as String : null;
    pageSize = safeToInt(json['pageSize']);
    totalPage = safeToInt(json['totalPage']);
    list = json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .where((i) => safeToInt(i['live_status']) == 1)
              .map(LiveFollowItem.fromJson)
              .toList()
        : null;
    count = safeToInt(json['count']);
    liveCount = safeToInt(json['live_count']);
  }
}
