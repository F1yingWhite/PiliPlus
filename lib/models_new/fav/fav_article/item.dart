import 'package:PiliPlus/models_new/fav/fav_article/author.dart';
import 'package:PiliPlus/models_new/fav/fav_article/cover.dart';
import 'package:PiliPlus/models_new/fav/fav_article/stat.dart';

class FavArticleItemModel {
  String? opusId;
  String? content;
  Author? author;
  Cover? cover;
  Stat? stat;
  String? pubTime;

  FavArticleItemModel({
    this.opusId,
    this.content,
    this.author,
    this.cover,
    this.stat,
    this.pubTime,
  });

  factory FavArticleItemModel.fromJson(Map<String, dynamic> json) =>
      FavArticleItemModel(
        opusId: json['opus_id'] is String ? json['opus_id'] as String : null,
        content: json['content'] is String ? json['content'] as String : null,
        author: json['author'] is Map<String, dynamic>
            ? Author.fromJson(json['author'] as Map<String, dynamic>)
            : null,
        cover: json['cover'] is Map<String, dynamic>
            ? Cover.fromJson(json['cover'] as Map<String, dynamic>)
            : null,
        stat: json['stat'] is Map<String, dynamic>
            ? Stat.fromJson(json['stat'] as Map<String, dynamic>)
            : null,
        pubTime: json['pub_time'] is String ? json['pub_time'] as String : null,
      );
}
