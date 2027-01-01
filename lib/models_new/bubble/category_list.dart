import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class CategoryList {
  String? id;
  String? name;
  int? type;

  CategoryList({this.id, this.name, this.type});

  factory CategoryList.fromJson(Map<String, dynamic> json) => CategoryList(
    id: safeToString(json['id']),
    name: safeToString(json['name']),
    type: safeToInt(json['type']),
  );
}
