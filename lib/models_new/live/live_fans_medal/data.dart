import 'package:PiliPlus/models_new/live/live_fans_medal/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class FansMedalData {
  List<FansMedalItem>? list;
  int? totalNumber;
  bool? hasMore;

  FansMedalData({
    this.list,
    this.hasMore,
  });

  FansMedalData.fromJson(Map<String, dynamic> json) {
    if (json['special_list'] case final List list when list.isNotEmpty) {
      this.list = list
          .whereType<Map<String, dynamic>>()
          .map(FansMedalItem.fromJson)
          .toList();
    }
    if (json['list'] case final List list when list.isNotEmpty) {
      (this.list ??= <FansMedalItem>[]).addAll(
        list.whereType<Map<String, dynamic>>().map(FansMedalItem.fromJson),
      );
    }
    final rawTotal = json['total_number'];
    totalNumber = rawTotal is num && !rawTotal.isFinite
        ? null
        : safeToInt(rawTotal);
    final pageInfo = json['page_info'];
    hasMore = pageInfo is Map<String, dynamic> && pageInfo['has_more'] is bool
        ? pageInfo['has_more'] as bool
        : null;
  }
}
