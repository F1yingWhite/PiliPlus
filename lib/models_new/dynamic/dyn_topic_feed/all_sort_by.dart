import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class AllSortBy {
  int? sortBy;
  String? sortName;

  AllSortBy({this.sortBy, this.sortName});

  factory AllSortBy.fromJson(Map<String, dynamic> json) => AllSortBy(
    sortBy: safeToInt(json['sort_by']),
    sortName: safeToString(json['sort_name']),
  );
}
