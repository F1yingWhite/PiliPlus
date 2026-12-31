import 'package:PiliPlus/models_new/space/space/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class UgcSeason {
  int? count;
  List<Item>? item;

  UgcSeason({this.count, this.item});

  factory UgcSeason.fromJson(Map<String, dynamic> json) => UgcSeason(
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Item.fromJson)
              .toList()
        : null,
  );
}
