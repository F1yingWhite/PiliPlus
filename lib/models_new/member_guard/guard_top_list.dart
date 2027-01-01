import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class GuardItem {
  int uid;
  String username;
  String face;
  int guardLevel;

  GuardItem({
    required this.uid,
    required this.username,
    required this.face,
    required this.guardLevel,
  });

  factory GuardItem.fromJson(Map<String, dynamic> json) => GuardItem(
    uid: safeToInt(json['uid']) ?? 0,
    username: safeToString(json['username']) ?? '',
    face: safeToString(json['face']) ?? '',
    guardLevel: safeToInt(json['guard_level']) ?? 0,
  );
}
