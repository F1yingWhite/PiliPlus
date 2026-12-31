import 'package:PiliPlus/models_new/article/article_list/stats.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ArticleListItemModel {
  int? id;
  String? title;
  List<String>? imageUrls;
  String? summary;
  String? dynIdStr;
  Stats? stats;

  ArticleListItemModel({
    this.id,
    this.title,
    this.imageUrls,
    this.summary,
    this.dynIdStr,
    this.stats,
  });

  factory ArticleListItemModel.fromJson(Map<String, dynamic> json) =>
      ArticleListItemModel(
        id: safeToInt(json['id']),
        title: json['title'] is String ? json['title'] as String : null,
        imageUrls: json['image_urls'] is List
            ? (json['image_urls'] as List).fromCast<String>()
            : null,
        summary: json['summary'] is String ? json['summary'] as String : null,
        dynIdStr: json['dyn_id_str'] is String
            ? json['dyn_id_str'] as String
            : null,
        stats: json['stats'] is Map<String, dynamic>
            ? Stats.fromJson(json['stats'] as Map<String, dynamic>)
            : null,
      );
}
