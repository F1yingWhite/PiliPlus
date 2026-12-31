import 'package:PiliPlus/models_new/pgc/pgc_review/author.dart';
import 'package:PiliPlus/models_new/pgc/pgc_review/stat.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class PgcReviewItemModel {
  Author? author;
  String? title;
  String? content;
  String? pushTimeStr;
  int? reviewId;
  int score;
  Stat? stat;
  int? articleId;

  PgcReviewItemModel({
    this.author,
    this.title,
    this.content,
    this.pushTimeStr,
    this.reviewId,
    required this.score,
    this.stat,
    this.articleId,
  });

  factory PgcReviewItemModel.fromJson(Map<String, dynamic> json) =>
      PgcReviewItemModel(
        articleId: safeToInt(json['article_id']),
        author: json['author'] is Map<String, dynamic>
            ? Author.fromJson(json['author'] as Map<String, dynamic>)
            : null,
        title: json['title'] is String ? json['title'] as String : null,
        content: json['content'] is String ? json['content'] as String : null,
        pushTimeStr: json['push_time_str'] is String
            ? json['push_time_str'] as String
            : null,
        reviewId: safeToInt(json['review_id']),
        score: (safeToInt(json['score']) ?? 0) ~/ 2,
        stat: json['stat'] is Map<String, dynamic>
            ? Stat.fromJson(json['stat'] as Map<String, dynamic>)
            : null,
      );
}
