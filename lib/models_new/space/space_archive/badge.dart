import 'package:PiliPlus/utils/parse_string.dart';

class Badge {
  String? text;

  Badge({
    this.text,
  });

  factory Badge.fromJson(Map<String, dynamic> json) => Badge(
    text: safeToString(json['text']),
  );
}
