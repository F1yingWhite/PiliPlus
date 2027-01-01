import 'package:PiliPlus/utils/parse_string.dart';

class SpaceTag {
  String? type;
  String? title;
  String? textColor;
  String? nightTextColor;
  String? backgroundColor;
  String? nightBackgroundColor;
  String? uri;
  String? icon;

  SpaceTag({
    this.type,
    this.title,
    this.textColor,
    this.nightTextColor,
    this.backgroundColor,
    this.nightBackgroundColor,
    this.uri,
    this.icon,
  });

  factory SpaceTag.fromJson(Map<String, dynamic> json) => SpaceTag(
    type: safeToString(json['type']),
    title: safeToString(json['title']),
    textColor: safeToString(json['text_color']),
    nightTextColor: safeToString(json['night_text_color']),
    backgroundColor: safeToString(json['background_color']),
    nightBackgroundColor: safeToString(json['night_background_color']),
    uri: safeToString(json['uri']),
    icon: safeToString(json['icon']),
  );
}
