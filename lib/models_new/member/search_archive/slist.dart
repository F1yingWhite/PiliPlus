import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class ListTag {
  int? tid;
  int? count;
  String? name;
  String? specialType;

  ListTag({this.tid, this.count, this.name, this.specialType});

  factory ListTag.fromJson(Map<String, dynamic> json) => ListTag(
    tid: safeToInt(json['tid']),
    count: safeToInt(json['count']),
    name: safeToString(json['name']),
    specialType: safeToString(json['special_type']),
  );
}
