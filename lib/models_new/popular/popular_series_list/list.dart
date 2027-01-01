import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class PopularSeriesListItem {
  int? number;
  String? name;

  PopularSeriesListItem({this.number, this.name});

  factory PopularSeriesListItem.fromJson(Map<String, dynamic> json) =>
      PopularSeriesListItem(
        number: safeToInt(json['number']),
        name: safeToString(json['name']),
      );
}
