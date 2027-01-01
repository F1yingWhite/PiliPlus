import 'package:PiliPlus/utils/parse_string.dart';

class Season {
  String? title;

  Season({
    this.title,
  });

  factory Season.fromJson(Map<String, dynamic> json) => Season(
    title: safeToString(json['title']),
  );
}
