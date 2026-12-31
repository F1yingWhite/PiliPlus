import 'package:PiliPlus/models_new/dynamic/dyn_mention/group.dart';

class DynMentionData {
  List<MentionGroup>? groups;

  DynMentionData({this.groups});

  factory DynMentionData.fromJson(Map<String, dynamic> json) => DynMentionData(
    groups: json['groups'] is List
        ? (json['groups'] as List)
              .whereType<Map<String, dynamic>>()
              .map(MentionGroup.fromJson)
              .toList()
        : null,
  );
}
