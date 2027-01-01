import 'package:PiliPlus/utils/parse_int.dart';

class Stat {
  int? view;
  int? danmaku;

  Stat({
    this.view,
    this.danmaku,
  });

  factory Stat.fromJson(Map<String, dynamic> json) => Stat(
    view: safeToInt(json['view']),
    danmaku: safeToInt(json['danmaku']),
  );
}
