import 'package:PiliPlus/models_new/space/space_article/stats.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';

class SpaceArticleItem {
  String? title;
  Stats? stats;
  List<String>? originImageUrls;
  String? uri;
  String? publishTimeText;

  SpaceArticleItem({
    this.title,
    this.stats,
    this.originImageUrls,
    this.uri,
    this.publishTimeText,
  });

  factory SpaceArticleItem.fromJson(Map<String, dynamic> json) =>
      SpaceArticleItem(
        title: json['title'] is String ? json['title'] as String : null,
        stats: json['stats'] is Map<String, dynamic>
            ? Stats.fromJson(json['stats'] as Map<String, dynamic>)
            : null,
        originImageUrls: json['origin_image_urls'] is List
            ? (json['origin_image_urls'] as List).fromCast<String>()
            : null,
        uri: json['uri'] is String ? json['uri'] as String : null,
        publishTimeText: json['publish_time_text'] is String
            ? json['publish_time_text'] as String
            : null,
      );
}
