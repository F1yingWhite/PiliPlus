import 'package:PiliPlus/models_new/dynamic/dyn_topic_feed/item.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_feed/topic_sort_by_conf.dart';
import 'package:PiliPlus/utils/parse_bool.dart';

class TopicCardList {
  bool? hasMore;
  List<TopicCardItem>? items;
  String? offset;
  TopicSortByConf? topicSortByConf;

  TopicCardList({
    this.hasMore,
    this.items,
    this.offset,
    this.topicSortByConf,
  });

  factory TopicCardList.fromJson(Map<String, dynamic> json) => TopicCardList(
    hasMore: safeToBool(json['has_more']),
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(TopicCardItem.fromJson)
              .toList()
        : null,
    offset: json['offset'] is String ? json['offset'] as String : null,
    topicSortByConf: json['topic_sort_by_conf'] is Map<String, dynamic>
        ? TopicSortByConf.fromJson(
            json['topic_sort_by_conf'] as Map<String, dynamic>,
          )
        : null,
  );
}
