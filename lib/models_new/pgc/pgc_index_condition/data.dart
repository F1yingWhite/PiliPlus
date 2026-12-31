import 'package:PiliPlus/models_new/pgc/pgc_index_condition/sort.dart';

class PgcIndexConditionData {
  List<PgcConditionFilter>? filter;
  List<PgcConditionOrder>? order;

  PgcIndexConditionData({this.filter, this.order});

  factory PgcIndexConditionData.fromJson(Map<String, dynamic> json) =>
      PgcIndexConditionData(
        filter: json['filter'] is List
            ? (json['filter'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(PgcConditionFilter.fromJson)
                  .toList()
            : null,
        order: json['order'] is List
            ? (json['order'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(PgcConditionOrder.fromJson)
                  .toList()
            : null,
      );
}
