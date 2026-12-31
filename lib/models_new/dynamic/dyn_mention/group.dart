import 'package:PiliPlus/models_new/dynamic/dyn_mention/item.dart';

class MentionGroup {
  String? groupName;
  List<MentionItem>? items;

  MentionGroup({this.groupName, this.items});

  factory MentionGroup.fromJson(Map<String, dynamic> json) => MentionGroup(
    groupName: json['group_name'] is String
        ? json['group_name'] as String
        : null,
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(MentionItem.fromJson)
              .toList()
        : null,
  );
}
