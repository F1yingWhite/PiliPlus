import 'package:PiliPlus/models_new/pgc/pgc_index_condition/value.dart';

class PgcCondition {
  String? field;
  String? name;

  PgcCondition({
    this.field,
    this.name,
  });
}

class PgcConditionFilter extends PgcCondition {
  List<PgcConditionValue>? values;

  PgcConditionFilter({super.field, super.name, this.values});

  factory PgcConditionFilter.fromJson(Map<String, dynamic> json) =>
      PgcConditionFilter(
        field: json['field'] is String ? json['field'] as String : null,
        name: json['name'] is String ? json['name'] as String : null,
        values: json['values'] is List
            ? (json['values'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(PgcConditionValue.fromJson)
                  .toList()
            : null,
      );
}

class PgcConditionOrder extends PgcCondition {
  String? sort;

  PgcConditionOrder({super.field, super.name, this.sort});

  factory PgcConditionOrder.fromJson(Map<String, dynamic> json) =>
      PgcConditionOrder(
        field: json['field'] is String ? json['field'] as String : null,
        name: json['name'] is String ? json['name'] as String : null,
        sort: json['sort'] is String ? json['sort'] as String : null,
      );
}
