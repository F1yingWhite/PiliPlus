import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/models_new/article/article_view/ops.dart';
import 'package:PiliPlus/models_new/article/article_view/opus.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ArticleViewData {
  int? id;
  String? title;
  Avatar? author;
  int? publishTime;
  List<String>? originImageUrls;
  int? type;
  String? content;
  String? dynIdStr;
  ArticleOpus? opus;
  List<ArticleOps>? ops;

  ArticleViewData({
    this.id,
    this.author,
    this.publishTime,
    this.originImageUrls,
    this.type,
    this.content,
    this.dynIdStr,
    this.opus,
    this.ops,
  });

  factory ArticleViewData.fromJson(Map<String, dynamic> json) =>
      ArticleViewData(
        id: safeToInt(json['id']),
        author: json['author'] is Map<String, dynamic>
            ? Avatar.fromJson(json['author'] as Map<String, dynamic>)
            : null,
        publishTime: safeToInt(json['publish_time']),
        originImageUrls: json['origin_image_urls'] is List
            ? (json['origin_image_urls'] as List).fromCast<String>()
            : null,
        type: safeToInt(json['type']),
        content: json['content'] is String ? json['content'] as String : null,
        dynIdStr: json['dyn_id_str'] is String
            ? json['dyn_id_str'] as String
            : null,
        opus: json['opus'] is Map<String, dynamic>
            ? ArticleOpus.fromJson(json['opus'] as Map<String, dynamic>)
            : null,
        ops: json['ops'] is List
            ? (json['ops'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(ArticleOps.fromJson)
                  .toList()
            : null,
      );
}
