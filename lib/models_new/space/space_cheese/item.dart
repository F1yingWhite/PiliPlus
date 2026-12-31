import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceCheeseItem {
  String? cover;
  List<String>? marks;
  int? seasonId;
  String? status;
  String? title;
  String? ctime;

  SpaceCheeseItem({
    this.cover,
    this.marks,
    this.seasonId,
    this.status,
    this.title,
    this.ctime,
  });

  factory SpaceCheeseItem.fromJson(Map<String, dynamic> json) =>
      SpaceCheeseItem(
        cover: json['cover'] is String ? json['cover'] as String : null,
        marks: json['marks'] is List
            ? (json['marks'] as List).fromCast<String>()
            : null,
        seasonId: safeToInt(json['season_id']),
        status: json['status'] is String ? json['status'] as String : null,
        title: json['title'] is String ? json['title'] as String : null,
        ctime: json['ctime'] is String ? json['ctime'] as String : null,
      );
}
