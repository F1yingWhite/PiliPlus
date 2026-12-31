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
    content = json['content'] as String?;
    if (content?.isNotEmpty == true) {
      url = json['url'] as String?;
      icon = json['icon'] as String?;
      iconNight = json['icon_night'] as String?;
      textColor = json['text_color'] as String? ?? '#999999';
      bgColor = json['bg_color'] as String? ?? '#e7e7e7';
      textColorNight = json['text_color_night'] as String? ?? '#727272';
      bgColorNight = json['bg_color_night'] as String? ?? '#2A2A2A';
    }
  }
}
