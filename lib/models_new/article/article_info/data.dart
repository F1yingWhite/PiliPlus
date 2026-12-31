import 'package:PiliPlus/models_new/article/article_info/stats.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ArticleInfoData {
  int? like;
  bool? favorite;
  Stats? stats;
  String? title;
  List<String>? originImageUrls;

  ArticleInfoData({
    this.like,
    this.favorite,
    this.stats,
    this.title,
    this.originImageUrls,
  });

  factory ArticleInfoData.fromJson(Map<String, dynamic> json) =>
      ArticleInfoData(
        like: safeToInt(json['like']),
        favorite: safeToBool(json['favorite']),
        stats: json['stats'] is Map<String, dynamic>
            ? Stats.fromJson(json['stats'] as Map<String, dynamic>)
            : null,
        title: json['title'] is String ? json['title'] as String : null,
        originImageUrls: json['origin_image_urls'] is List
            ? (json['origin_image_urls'] as List).fromCast<String>()
            : null,
      );
}
