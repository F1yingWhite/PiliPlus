import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class MentionItem with MultiSelectData {
  final String? face;
  final int? fans;
  final String? name;
  final String? uid;

  MentionItem({
    required this.face,
    this.fans,
    required this.name,
    required this.uid,
  });

  factory MentionItem.fromJson(Map<String, dynamic> json) => MentionItem(
    face: safeToString(json['face']),
    fans: safeToInt(json['fans']),
    name: safeToString(json['name']),
    uid: safeToString(json['uid']),
  );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is MentionItem) {
      return uid == other.uid;
    }
    return false;
  }

  @override
  int get hashCode => uid.hashCode;
}
