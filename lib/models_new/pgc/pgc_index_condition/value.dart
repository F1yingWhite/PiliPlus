import 'package:PiliPlus/utils/parse_string.dart';

class PgcConditionValue {
  String? keyword;
  String? name;

  PgcConditionValue({
    this.keyword,
    this.name,
  });

  PgcConditionValue.fromJson(Map json) {
    keyword = safeToString(json['keyword']);
    name = safeToString(json['name']);
  }
}
