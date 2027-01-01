import 'package:PiliPlus/utils/parse_string.dart';

class NewEp {
  String? desc;
  String? title;

  NewEp({this.desc, this.title});

  factory NewEp.fromJson(Map<String, dynamic> json) => NewEp(
    desc: safeToString(json['desc']),
    title: safeToString(json['title']),
  );
}
