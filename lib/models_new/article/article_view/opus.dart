import 'package:PiliPlus/models/dynamics/article_content_model.dart';

class ArticleOpus {
  List<ArticleContentModel>? content;

  ArticleOpus.fromJson(Map<String, dynamic> json) {
    final contentMap = json['content'];
    if (contentMap is Map<String, dynamic> &&
        contentMap['paragraphs'] is List) {
      content = (contentMap['paragraphs'] as List)
          .whereType<Map<String, dynamic>>()
          .map(ArticleContentModel.fromJson)
          .toList();
    }
  }
}
