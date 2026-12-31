import 'package:PiliPlus/models_new/fav/fav_topic/page_info.dart';
import 'package:PiliPlus/models_new/fav/fav_topic/topic_item.dart';

class TopicList {
  List<FavTopicItem>? topicItems;
  PageInfo? pageInfo;

  TopicList({this.topicItems, this.pageInfo});

  factory TopicList.fromJson(Map<String, dynamic> json) => TopicList(
    topicItems: json['topic_items'] is List
        ? (json['topic_items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(FavTopicItem.fromJson)
              .toList()
        : null,
    pageInfo: json['page_info'] is Map<String, dynamic>
        ? PageInfo.fromJson(json['page_info'] as Map<String, dynamic>)
        : null,
  );
}
