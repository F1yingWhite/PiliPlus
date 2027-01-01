import 'package:PiliPlus/utils/parse_int.dart';

class Senior {
  int? status;

  Senior({this.status});

  factory Senior.fromJson(Map<String, dynamic> json) => Senior(
    status: safeToInt(json['status']),
  );
}
