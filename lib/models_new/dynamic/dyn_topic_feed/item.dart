import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_feed/fold_card_item.dart';

class TopicCardItem {
  FoldCardItem? foldCardItem;
  DynamicItemModel? dynamicCardItem;
  String? topicType;

  TopicCardItem({this.dynamicCardItem, this.foldCardItem, this.topicType});

  factory TopicCardItem.fromJson(Map<String, dynamic> json) => TopicCardItem(
    dynamicCardItem: json['dynamic_card_item'] is Map<String, dynamic>
        ? DynamicItemModel.fromJson(
            json['dynamic_card_item'] as Map<String, dynamic>,
          )
        : null,
    foldCardItem: json['fold_card_item'] is Map<String, dynamic>
        ? FoldCardItem.fromJson(
            json['fold_card_item'] as Map<String, dynamic>,
          )
        : null,
    topicType: json['topic_type'] is String
        ? json['topic_type'] as String
        : null,
  );
}
