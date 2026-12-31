import 'package:PiliPlus/models_new/blacklist/list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class BlackListData {
  List<BlackListItem>? list;
  int? total;

  BlackListData({this.list, this.total});

  factory BlackListData.fromJson(Map<String, dynamic> json) => BlackListData(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(BlackListItem.fromJson)
              .toList()
        : null,
    total: safeToInt(json['total']),
  );
}
