import 'package:PiliPlus/utils/parse_int.dart';

class Stat {
  int? follow;
  int? view;

  Stat({this.follow, this.view});

  factory Stat.fromJson(Map<String, dynamic> json) => Stat(
    follow: safeToInt(json['follow']) ?? 0,
    view: safeToInt(json['view']) ?? 0,
  );
}
