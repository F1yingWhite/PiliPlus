import 'package:PiliPlus/utils/parse_int.dart';

class Page {
  int? id;

  Page({
    this.id,
  });

  factory Page.fromJson(Map<String, dynamic> json) => Page(
    id: safeToInt(json['id']),
  );
}
