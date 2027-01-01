import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Emoticon {
  String? emoji;
  String? url;
  int? width;
  int? height;
  String? emoticonUnique;
  int? perm;
  String? unlockShowText;
  String? unlockShowColor;

  Emoticon({
    this.emoji,
    this.url,
    this.width,
    this.height,
    this.emoticonUnique,
    this.perm,
    this.unlockShowText,
    this.unlockShowColor,
  });

  factory Emoticon.fromJson(Map<String, dynamic> json) => Emoticon(
    emoji: safeToString(json['emoji']),
    url: safeToString(json['url']),
    width: safeToInt(json['width']),
    height: safeToInt(json['height']),
    emoticonUnique: safeToString(json['emoticon_unique']),
    perm: safeToInt(json['perm']),
    unlockShowText: safeToString(json['unlock_show_text']),
    unlockShowColor: safeToString(json['unlock_show_color']),
  );
}
