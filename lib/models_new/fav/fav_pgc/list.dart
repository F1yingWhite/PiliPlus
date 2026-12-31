import 'package:PiliPlus/models_new/fav/fav_pgc/new_ep.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class FavPgcItemModel with MultiSelectData {
  int? seasonId;
  String? title;
  String? cover;
  int? isFinish;
  String? badge;
  NewEp? newEp;
  String? renewalTime;
  String? progress;

  FavPgcItemModel({
    this.seasonId,
    this.title,
    this.cover,
    this.isFinish,
    this.badge,
    this.newEp,
    this.renewalTime,
    this.progress,
  });

  factory FavPgcItemModel.fromJson(
    Map<String, dynamic> json,
  ) => FavPgcItemModel(
    seasonId: safeToInt(json['season_id']),
    title: json['title'] is String ? json['title'] as String : null,
    cover: json['cover'] is String ? json['cover'] as String : null,
    isFinish: safeToInt(json['is_finish']),
    badge: json['badge'] is String ? json['badge'] as String : null,
    newEp: json['new_ep'] is Map<String, dynamic>
        ? NewEp.fromJson(json['new_ep'] as Map<String, dynamic>)
        : null,
    renewalTime: json['renewal_time'] is String
        ? json['renewal_time'] as String
        : null,
    progress: json['progress'] is String && (json['progress'] as String).isNotEmpty
        ? json['progress'] as String
        : null,
  );
}
