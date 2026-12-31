import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class LikeArchive {
  int? count;
  List<SpaceArchiveItem>? item;

  LikeArchive({this.count, this.item});

  factory LikeArchive.fromJson(Map<String, dynamic> json) => LikeArchive(
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceArchiveItem.fromJson)
              .toList()
        : null,
  );
}
