import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class ArticleListInfo {
  int? id;
  String? name;
  String? imageUrl;
  int? updateTime;
  int? words;
  int? read;
  int? articlesCount;

  ArticleListInfo({
    this.id,
    this.name,
    this.imageUrl,
    this.updateTime,
    this.words,
    this.read,
    this.articlesCount,
  });

  factory ArticleListInfo.fromJson(Map<String, dynamic> json) =>
      ArticleListInfo(
        id: safeToInt(json['id']),
        name: safeToString(json['name']),
        imageUrl: safeToString(json['image_url']),
        updateTime: safeToInt(json['update_time']),
        words: safeToInt(json['words']),
        read: safeToInt(json['read']),
        articlesCount: safeToInt(json['articles_count']),
      );
}
