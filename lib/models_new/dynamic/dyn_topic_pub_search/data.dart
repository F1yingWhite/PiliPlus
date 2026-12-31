import 'package:PiliPlus/models_new/dynamic/dyn_topic_pub_search/page_info.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_top/topic_item.dart';

class TopicPubSearchData {
  List<TopicItem>? topicItems;
  PageInfo? pageInfo;

  TopicPubSearchData({
    this.topicItems,
    this.pageInfo,
  });

  factory TopicPubSearchData.fromJson(Map<String, dynamic> json) =>
      TopicPubSearchData(
        topicItems: json['topic_items'] is List
            ? (json['topic_items'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(TopicItem.fromJson)
                  .toList()
            : null,
        pageInfo: json['page_info'] is Map<String, dynamic>
            ? PageInfo.fromJson(json['page_info'] as Map<String, dynamic>)
            : null,
      );
}
