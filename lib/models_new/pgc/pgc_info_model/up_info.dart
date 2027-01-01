import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class UpInfo {
  String? avatar;
  int? mid;
  String? uname;

  UpInfo({
    this.avatar,
    this.mid,
    this.uname,
  });

  factory UpInfo.fromJson(Map<String, dynamic> json) => UpInfo(
    avatar: safeToString(json['avatar']),
    mid: safeToInt(json['mid']),
    uname: safeToString(json['uname']),
  );
}
