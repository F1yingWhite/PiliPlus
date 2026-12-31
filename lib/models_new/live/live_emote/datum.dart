import 'package:PiliPlus/models_new/live/live_emote/emoticon.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class LiveEmoteDatum {
  List<Emoticon>? emoticons;
  int? pkgType;
  String? currentCover;

  LiveEmoteDatum({
    this.emoticons,
    this.pkgType,
    this.currentCover,
  });

  factory LiveEmoteDatum.fromJson(Map<String, dynamic> json) => LiveEmoteDatum(
    emoticons: json['emoticons'] is List
        ? (json['emoticons'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Emoticon.fromJson)
              .toList()
        : null,
    pkgType: safeToInt(json['pkg_type']),
    currentCover: json['current_cover'] is String
        ? json['current_cover'] as String
        : null,
  );
}
