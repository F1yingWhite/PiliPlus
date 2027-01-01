import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class User {
  int? mid;
  String? nickname;
  String? avatar;

  User({
    this.mid,
    this.nickname,
    this.avatar,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    mid: safeToInt(json['mid']),
    nickname: safeToString(json['nickname']),
    avatar: safeToString(json['avatar']),
  );
}
