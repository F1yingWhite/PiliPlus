import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class DanmakuBlockDataModel {
  late List<SimpleRule> rule;
  late List<SimpleRule> rule1;
  late List<SimpleRule> rule2;
  String? toast;
  int? valid;
  int? ver;

  DanmakuBlockDataModel.fromJson(Map<String, dynamic> json) {
    rule = <SimpleRule>[];
    rule1 = <SimpleRule>[];
    rule2 = <SimpleRule>[];
    if (json['rule'] case List list) {
      for (final e in list.whereType<Map<String, dynamic>>()) {
        final id = safeToInt(e['id']);
        final type = safeToInt(e['type']);
        final filter = e['filter'];
        if (id == null || type == null || filter is! String) continue;
        final item = SimpleRule(id: id, type: type, filter: filter);
        switch (item.type) {
          case 0:
            rule.add(item);
          case 1:
            rule1.add(item);
          case 2:
            rule2.add(item);
        }
      }
    }
    toast = nonNullOrEmptyString(json['toast']);
    valid = safeToInt(json['valid']);
    ver = safeToInt(json['ver']);
  }
}

class SimpleRule {
  late final int id;
  late final int type;
  late final String filter;

  SimpleRule({
    required this.id,
    required this.type,
    required this.filter,
  });

  SimpleRule.fromJson(Map<String, dynamic> json) {
    id = safeToInt(json['id']) ?? 0;
    type = safeToInt(json['type']) ?? 0;
    filter = safeToString(json['filter']) ?? '';
  }
}
