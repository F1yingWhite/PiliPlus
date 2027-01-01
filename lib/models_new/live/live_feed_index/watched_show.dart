import 'package:PiliPlus/utils/parse_string.dart';

class WatchedShow {
  String? textLarge;

  WatchedShow({
    this.textLarge,
  });

  factory WatchedShow.fromJson(Map<String, dynamic> json) => WatchedShow(
    textLarge: safeToString(json['text_large']),
  );
}
