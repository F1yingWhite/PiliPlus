import 'package:PiliPlus/utils/parse_string.dart';

class BasicInfo {
  String? icon;
  String? title;
  String? jumpUri;

  BasicInfo({this.icon, this.title, this.jumpUri});

  factory BasicInfo.fromJson(Map<String, dynamic> json) => BasicInfo(
    icon: safeToString(json['icon']),
    title: safeToString(json['title']),
    jumpUri: safeToString(json['jump_uri']),
  );
}
