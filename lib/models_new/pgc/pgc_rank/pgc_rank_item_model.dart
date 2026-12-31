import 'package:PiliPlus/models_new/pgc/pgc_rank/new_ep.dart';
import 'package:PiliPlus/models_new/pgc/pgc_rank/stat.dart';

class PgcRankItemModel {
  String? cover;
  NewEp? newEp;
  Stat? stat;
  String? title;
  String? url;

  PgcRankItemModel({
    this.cover,
    this.newEp,
    this.stat,
    this.title,
    this.url,
  });

  factory PgcRankItemModel.fromJson(Map<String, dynamic> json) =>
      PgcRankItemModel(
        cover: json['cover'] is String ? json['cover'] as String : null,
        newEp: json['new_ep'] is Map<String, dynamic>
            ? NewEp.fromJson(json['new_ep'] as Map<String, dynamic>)
            : null,
        stat: json['stat'] is Map<String, dynamic>
            ? Stat.fromJson(json['stat'] as Map<String, dynamic>)
            : null,
        title: json['title'] is String ? json['title'] as String : null,
        url: json['url'] is String ? json['url'] as String : null,
      );
}
