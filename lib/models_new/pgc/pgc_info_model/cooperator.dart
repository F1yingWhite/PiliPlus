import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Cooperator {
  int? mid;
  String? avatar;
  String? nickName;
  String? role;

  Cooperator({
    this.mid,
    this.avatar,
    this.nickName,
    this.role,
  });

  factory Cooperator.fromJson(Map<String, dynamic> json) => Cooperator(
    mid: safeToInt(json['mid']),
    avatar: safeToString(json['avatar']),
    nickName: safeToString(json['nick_name']),
    role: safeToString(json['role']),
  );
}
