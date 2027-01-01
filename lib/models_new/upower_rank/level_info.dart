import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class LevelInfo {
  int? privilegeType;
  String? name;
  int? memberTotal;

  LevelInfo({this.privilegeType, this.name, this.memberTotal});

  factory LevelInfo.fromJson(Map<String, dynamic> json) => LevelInfo(
    privilegeType: safeToInt(json['privilege_type']),
    name: safeToString(json['name']),
    memberTotal: safeToInt(json['member_total']),
  );
}
