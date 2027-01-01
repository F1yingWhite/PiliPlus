import 'package:PiliPlus/utils/parse_string.dart';

class Cover {
  String? url;

  Cover({this.url});

  factory Cover.fromJson(Map<String, dynamic> json) => Cover(
    url: safeToString(json['url']),
  );
}
