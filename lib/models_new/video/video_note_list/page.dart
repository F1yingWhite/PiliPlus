import 'package:PiliPlus/utils/parse_int.dart';

class Page {
  int? total;

  Page({this.total});

  factory Page.fromJson(Map<String, dynamic> json) => Page(
    total: safeToInt(json['total']),
  );
}
