import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class CoinArchive {
  int? count;
  List<SpaceArchiveItem>? item;

  CoinArchive({this.count, this.item});

  factory CoinArchive.fromJson(Map<String, dynamic> json) => CoinArchive(
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceArchiveItem.fromJson)
              .toList()
        : null,
  );
}
