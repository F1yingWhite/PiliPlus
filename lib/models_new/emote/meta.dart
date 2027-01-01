import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Meta {
  int? size;
  String? alias;

  Meta({
    this.size,
    this.alias,
  });

  factory Meta.fromJson(Map<String, dynamic> json) => Meta(
    size: safeToInt(json['size']),
    alias: safeToString(json['alias']),
  );
}
