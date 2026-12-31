import 'package:PiliPlus/models_new/space/space_article/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceArticleData {
  int? count;
  List<SpaceArticleItem>? item;
  int? listsCount;

  SpaceArticleData({this.count, this.item, this.listsCount});

  factory SpaceArticleData.fromJson(Map<String, dynamic> json) =>
      SpaceArticleData(
        count: safeToInt(json['count']),
        item: json['item'] is List
            ? (json['item'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(SpaceArticleItem.fromJson)
                  .toList()
            : null,
        listsCount: safeToInt(json['lists_count']),
      );
}
