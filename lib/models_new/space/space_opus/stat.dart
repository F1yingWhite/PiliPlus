import 'package:PiliPlus/utils/parse_string.dart';

class Stat {
  String? like;

  Stat({this.like});

  factory Stat.fromJson(Map<String, dynamic> json) => Stat(
    like: safeToString(json['like']),
  );
}
