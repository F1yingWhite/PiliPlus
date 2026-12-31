import 'package:PiliPlus/models_new/pgc/pgc_index_result/list.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class PgcIndexResult {
  int? hasNext;
  List<PgcIndexItem>? list;

  PgcIndexResult({this.hasNext, this.list});

  factory PgcIndexResult.fromJson(Map<String, dynamic> json) => PgcIndexResult(
    hasNext: safeToInt(json['has_next']),
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(PgcIndexItem.fromJson)
              .toList()
        : null,
  );
}
