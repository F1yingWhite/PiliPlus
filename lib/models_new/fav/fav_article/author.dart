import 'package:PiliPlus/utils/parse_string.dart';

class Author {
  String? name;

  Author({this.name});

  factory Author.fromJson(Map<String, dynamic> json) => Author(
    name: safeToString(json['name']),
  );
}
