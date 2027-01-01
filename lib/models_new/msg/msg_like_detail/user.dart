import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class MsgLikeDetailUser {
  int? mid;
  String? nickname;
  String? avatar;

  MsgLikeDetailUser({
    this.mid,
    this.nickname,
    this.avatar,
  });

  factory MsgLikeDetailUser.fromJson(Map<String, dynamic> json) =>
      MsgLikeDetailUser(
        mid: safeToInt(json['mid']),
        nickname: safeToString(json['nickname']),
        avatar: safeToString(json['avatar']),
      );
}
