import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Comic {
  int? count;
  List<SpaceArchiveItem>? item;

  Comic({this.count, this.item});

  factory Comic.fromJson(Map<String, dynamic> json) => Comic(
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceArchiveItem.fromJson)
              .toList()
        : null,
  );
}
