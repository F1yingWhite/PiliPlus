import 'package:PiliPlus/models_new/fav/fav_topic/topic_list.dart';

class FavTopicData {
  TopicList? topicList;

  FavTopicData({this.topicList});

  factory FavTopicData.fromJson(Map<String, dynamic> json) => FavTopicData(
    topicList: json['topic_list'] is Map<String, dynamic>
        ? TopicList.fromJson(json['topic_list'] as Map<String, dynamic>)
        : null,
  );
}
