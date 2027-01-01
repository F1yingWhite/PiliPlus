import 'package:PiliPlus/utils/parse_string.dart';

class LiveSecondTag {
  String? name;
  String? sortType;

  LiveSecondTag({
    this.name,
    this.sortType,
  });

  factory LiveSecondTag.fromJson(Map json) => LiveSecondTag(
    name: safeToString(json['name']),
    sortType: safeToString(json['sort_type']),
  );
}
