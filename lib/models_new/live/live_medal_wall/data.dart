import 'package:PiliPlus/models_new/live/live_medal_wall/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MedalWallData {
  List<MedalWallItem>? list;
  int? count;
  String? name;
  String? icon;

  MedalWallData({
    this.list,
    this.count,
    this.name,
    this.icon,
  });

  factory MedalWallData.fromJson(Map<String, dynamic> json) => MedalWallData(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(MedalWallItem.fromJson)
              .toList()
        : null,
    count: safeToInt(json['count']),
    name: json['name'] is String ? json['name'] as String : null,
    icon: json['icon'] is String ? json['icon'] as String : null,
  );
}
