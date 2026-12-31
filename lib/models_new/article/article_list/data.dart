import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/article/article_list/article.dart';
import 'package:PiliPlus/models_new/article/article_list/list.dart';

class ArticleListData {
  ArticleListInfo? list;
  List<ArticleListItemModel>? articles;
  Owner? author;

  ArticleListData({
    this.list,
    this.articles,
    this.author,
  });

  factory ArticleListData.fromJson(Map<String, dynamic> json) =>
      ArticleListData(
        list: json['list'] is Map<String, dynamic>
            ? ArticleListInfo.fromJson(json['list'] as Map<String, dynamic>)
            : null,
        articles: json['articles'] is List
            ? (json['articles'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(ArticleListItemModel.fromJson)
                  .toList()
            : null,
        author: json['author'] is Map<String, dynamic>
            ? Owner.fromJson(json['author'] as Map<String, dynamic>)
            : null,
      );
}
