import 'package:PiliPlus/models_new/space/space/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Cheese {
  int? count;
  List<Item>? item;

  Cheese({this.count, this.item});

  factory Cheese.fromJson(Map<String, dynamic> json) => Cheese(
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Item.fromJson)
              .toList()
        : null,
  );
}
