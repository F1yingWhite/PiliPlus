import 'package:PiliPlus/models_new/space/space/item.dart';

class SpaceSeries {
  List<Item>? item;

  SpaceSeries({this.item});

  factory SpaceSeries.fromJson(Map<String, dynamic> json) => SpaceSeries(
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Item.fromJson)
              .toList()
        : null,
  );
}
