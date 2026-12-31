import 'package:PiliPlus/models_new/sub/sub/list.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SubData {
  int? count;
  List<SubItemModel>? list;
  bool? hasMore;

  SubData({this.count, this.list, this.hasMore});

  factory SubData.fromJson(Map<String, dynamic> json) => SubData(
    count: safeToInt(json['count']),
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SubItemModel.fromJson)
              .toList()
        : null,
    hasMore: safeToBool(json['has_more']),
  );
}
