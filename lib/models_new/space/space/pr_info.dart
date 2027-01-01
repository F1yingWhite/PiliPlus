import 'package:PiliPlus/utils/parse_string.dart';

class SpacePrInfo {
  SpacePrInfo(
    this.content,
    this.url,
    this.icon,
    this.iconNight,
    this.textColor,
    this.bgColor,
    this.textColorNight,
    this.bgColorNight,
  );

  String? content;
  String? url;
  String? icon;
  String? iconNight;
  String textColor = '#999999';
  String bgColor = '#e7e7e7';
  String textColorNight = '#727272';
  String bgColorNight = '#2A2A2A';

  SpacePrInfo.fromJson(Map<String, dynamic> json) {
    content = safeToString(json['content']);
    if (content?.isNotEmpty == true) {
      url = safeToString(json['url']);
      icon = safeToString(json['icon']);
      iconNight = safeToString(json['icon_night']);
      textColor = safeToString(json['text_color']) ?? '#999999';
      bgColor = safeToString(json['bg_color']) ?? '#e7e7e7';
      textColorNight = safeToString(json['text_color_night']) ?? '#727272';
      bgColorNight = safeToString(json['bg_color_night']) ?? '#2A2A2A';
    }
  }
}
