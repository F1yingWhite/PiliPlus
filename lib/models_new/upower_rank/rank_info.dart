import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class UpowerRankInfo {
  int? mid;
  String? nickname;
  String? avatar;
  int? day;

  UpowerRankInfo({
    this.mid,
    this.nickname,
    this.avatar,
    this.day,
  });

  factory UpowerRankInfo.fromJson(Map<String, dynamic> json) => UpowerRankInfo(
    mid: safeToInt(json['mid']),
    nickname: safeToString(json['nickname']),
    avatar: safeToString(json['avatar']),
    day: safeToInt(json['day']),
  );
}
