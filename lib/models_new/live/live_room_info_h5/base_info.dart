import 'package:PiliPlus/utils/parse_string.dart';

class BaseInfo {
  String? uname;
  String? face;

  BaseInfo({this.uname, this.face});

  factory BaseInfo.fromJson(Map<String, dynamic> json) => BaseInfo(
    uname: safeToString(json['uname']),
    face: safeToString(json['face']),
  );
}
