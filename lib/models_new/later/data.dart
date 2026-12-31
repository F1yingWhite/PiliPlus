import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class LaterData {
  int? count;
  List<LaterItemModel>? list;

  LaterData({this.count, this.list});

  factory LaterData.fromJson(Map<String, dynamic> json) => LaterData(
    count: safeToInt(json['count']),
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(LaterItemModel.fromJson)
              .toList()
        : null,
  );
}
