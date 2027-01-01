import 'package:PiliPlus/utils/parse_int.dart';

class PageInfo {
  int? total;

  PageInfo({this.total});

  factory PageInfo.fromJson(Map<String, dynamic> json) => PageInfo(
    total: safeToInt(json['total']),
  );
}
