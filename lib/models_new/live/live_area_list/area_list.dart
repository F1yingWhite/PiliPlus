import 'package:PiliPlus/models_new/live/live_area_list/area_item.dart';

class AreaList {
  String? name;
  List<AreaItem>? areaList;

  AreaList({this.name, this.areaList});

  factory AreaList.fromJson(Map<String, dynamic> json) => AreaList(
    name: json['name'] is String ? json['name'] as String : '',
    areaList: json['area_list'] is List
        ? (json['area_list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(AreaItem.fromJson)
              .toList()
        : null,
  );
}
