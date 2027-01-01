import 'package:PiliPlus/utils/parse_string.dart';

class Area {
  String? name;

  Area({this.name});

  factory Area.fromJson(Map<String, dynamic> json) => Area(
    name: safeToString(json['name']),
  );
}
