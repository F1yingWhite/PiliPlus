import 'package:PiliPlus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:PiliPlus/models_new/live/live_second_list/tag.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class LiveSecondData {
  int? count;
  List<CardLiveItem>? cardList;
  List<LiveSecondTag>? newTags;

  LiveSecondData({
    this.count,
    this.cardList,
    this.newTags,
  });

  factory LiveSecondData.fromJson(Map<String, dynamic> json) => LiveSecondData(
    count: safeToInt(json['count']),
    cardList: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .whereNotBlocked((e) => safeToInt(e['uid']))
              .map(CardLiveItem.fromJson)
              .toList()
        : null,
    newTags: json['new_tags'] is List
        ? (json['new_tags'] as List)
              .whereType<Map<String, dynamic>>()
              .map(LiveSecondTag.fromJson)
              .toList()
        : null,
  );
}
