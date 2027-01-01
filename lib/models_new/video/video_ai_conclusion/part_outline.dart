import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class PartOutline {
  int? timestamp;
  String? content;

  PartOutline({this.timestamp, this.content});

  factory PartOutline.fromJson(Map<String, dynamic> json) => PartOutline(
    timestamp: safeToInt(json['timestamp']),
    content: safeToString(json['content']),
  );
}
