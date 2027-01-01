import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Ogv {
  String? typeName;
  int? seasonId;

  Ogv({
    this.typeName,
    this.seasonId,
  });

  factory Ogv.fromJson(Map<String, dynamic> json) => Ogv(
    typeName: safeToString(json['type_name']),
    seasonId: safeToInt(json['season_id']),
  );
}
