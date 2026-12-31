import 'package:PiliPlus/models_new/space/space/list.dart';
import 'package:PiliPlus/models_new/space/space_article/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Article {
  int? count;
  List<SpaceArticleItem>? item;
  int? listsCount;
  List<ListItem>? lists;

  Article({this.count, this.item, this.listsCount, this.lists});

  factory Article.fromJson(Map<String, dynamic> json) => Article(
    count: safeToInt(json['count']),
    item: json['item'] is List
        ? (json['item'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceArticleItem.fromJson)
              .toList()
        : null,
    listsCount: safeToInt(json['lists_count']),
    lists: json['lists'] is List
        ? (json['lists'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ListItem.fromJson)
              .toList()
        : null,
  );
}
