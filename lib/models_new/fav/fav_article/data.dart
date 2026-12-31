import 'package:PiliPlus/models_new/fav/fav_article/item.dart';
import 'package:PiliPlus/utils/parse_bool.dart';

class FavArticleData {
  List<FavArticleItemModel>? items;
  bool? hasMore;

  FavArticleData({
    this.items,
    this.hasMore,
  });

  factory FavArticleData.fromJson(Map<String, dynamic> json) => FavArticleData(
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(FavArticleItemModel.fromJson)
              .toList()
        : null,
    hasMore: safeToBool(json['has_more']),
  );
}
