import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class PgcIndexItem {
  String? badge;
  String? cover;
  String? indexShow;
  String? order;
  int? seasonId;
  String? title;

  PgcIndexItem({
    this.badge,
    this.cover,
    this.indexShow,
    this.order,
    this.seasonId,
    this.title,
  });

  factory PgcIndexItem.fromJson(Map<String, dynamic> json) => PgcIndexItem(
    badge: safeToString(json['badge']),
    cover: safeToString(json['cover']),
    indexShow: safeToString(json['index_show']),
    order: safeToString(json['order']),
    seasonId: safeToInt(json['season_id']),
    title: safeToString(json['title']),
  );
}
