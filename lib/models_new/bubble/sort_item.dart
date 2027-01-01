import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class SortItem {
  int? sortType;
  String? text;

  SortItem({this.sortType, this.text});

  factory SortItem.fromJson(Map<String, dynamic> json) => SortItem(
    sortType: safeToInt(json['sort_type']),
    text: safeToString(json['text']),
  );
}
