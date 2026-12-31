import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceSeason {
  int? count;
  List<SpaceArchiveItem>? item;

  SpaceSeason({this.count, this.item});

  factory SpaceSeason.fromJson(Map<String, dynamic> json) => SpaceSeason(
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceArchiveItem.fromJson)
              .toList()
        : null,
  );
}
