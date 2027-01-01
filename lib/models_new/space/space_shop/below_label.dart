import 'package:PiliPlus/utils/parse_string.dart';

class BelowLabel {
  String? title;

  BelowLabel({
    this.title,
  });

  factory BelowLabel.fromJson(Map<String, dynamic> json) => BelowLabel(
    title: safeToString(json['title']),
  );
}
