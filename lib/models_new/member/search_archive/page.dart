import 'package:PiliPlus/utils/parse_int.dart';

class Page {
  int? count;

  Page({this.count});

  factory Page.fromJson(Map<String, dynamic> json) => Page(
    count: safeToInt(json['count']),
  );
}
