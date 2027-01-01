import 'package:PiliPlus/utils/parse_string.dart';

class DynReactionItem {
  String? action;
  String? face;
  String? mid;
  String? name;

  DynReactionItem({
    this.action,
    this.face,
    this.mid,
    this.name,
  });

  factory DynReactionItem.fromJson(Map<String, dynamic> json) =>
      DynReactionItem(
        action: safeToString(json['action']),
        face: safeToString(json['face']),
        mid: safeToString(json['mid']),
        name: safeToString(json['name']),
      );
}
