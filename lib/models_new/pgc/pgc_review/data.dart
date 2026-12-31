import 'package:PiliPlus/models_new/pgc/pgc_review/list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class PgcReviewData {
  List<PgcReviewItemModel>? list;
  String? next;
  int? count;

  PgcReviewData({this.list, this.next, this.count});

  factory PgcReviewData.fromJson(Map<String, dynamic> json) => PgcReviewData(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(PgcReviewItemModel.fromJson)
              .toList()
        : null,
    next: json['next'] is String ? json['next'] as String : null,
    count: safeToInt(json['count']) ?? safeToInt(json['total']),
  );
}
