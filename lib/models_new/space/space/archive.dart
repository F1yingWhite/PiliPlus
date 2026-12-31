import 'package:PiliPlus/models_new/space/space/order.dart';
import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Archive {
  List<Order>? order;
  int? count;
  List<SpaceArchiveItem>? item;

  Archive({this.order, this.count, this.item});

  factory Archive.fromJson(Map<String, dynamic> json) => Archive(
    order: json['order'] is List
        ? (json['order'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Order.fromJson)
              .toList()
        : null,
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceArchiveItem.fromJson)
              .toList()
        : null,
  );
}
