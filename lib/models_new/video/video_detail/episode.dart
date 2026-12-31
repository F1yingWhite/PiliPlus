import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models/common/episode_panel_type.dart';
import 'package:PiliPlus/models/common/pgc_episode_type.dart';
import 'package:PiliPlus/models_new/video/video_detail/arc.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/utils/parse_int.dart';

typedef ShowEpisodes = void Function({
  required EpisodeType? type,
  PgcEpisodeType? episodeType,
});

class BaseEpisodeItem {
  int? id;
  int? aid;
  int? cid;
  int? epId;
  String? bvid;
  String? badge;
  String? title;
  String? cover;

  PBadgeType get badgeType => switch (badge) {
    '预告' => .gray,
    '限免' => .free,
    _ => .primary,
  };

  BaseEpisodeItem({
    this.id,
    this.aid,
    this.cid,
    this.epId,
    this.bvid,
    this.badge,
    this.title,
    this.cover,
  });
}

class EpisodeItem extends BaseEpisodeItem {
  int? seasonId;
  int? sectionId;
  int? attribute;
  Arc? arc;
  Part? page;
  List<Part>? pages;
  @override
  String? get cover => arc?.pic;

  EpisodeItem({
    this.seasonId,
    this.sectionId,
    super.id,
    super.aid,
    super.cid,
    super.title,
    this.attribute,
    this.arc,
    this.page,
    super.bvid,
    this.pages,
    super.badge,
  });

  factory EpisodeItem.fromJson(Map<String, dynamic> json) => EpisodeItem(
    seasonId: safeToInt(json['season_id']),
    sectionId: safeToInt(json['section_id']),
    id: safeToInt(json['id']),
    aid: safeToInt(json['aid']),
    cid: safeToInt(json['cid']),
    title: json['title'] is String ? json['title'] as String : null,
    attribute: safeToInt(json['attribute']),
    arc: json['arc'] is Map<String, dynamic>
        ? Arc.fromJson(json['arc'] as Map<String, dynamic>)
        : null,
    page: json['page'] is Map<String, dynamic>
        ? Part.fromJson(json['page'] as Map<String, dynamic>)
        : null,
    bvid: json['bvid'] is String ? json['bvid'] as String : null,
    pages: json['pages'] is List
        ? (json['pages'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Part.fromJson)
              .toList()
        : null,
    badge: json['badge'] is String ? json['badge'] as String : null,
  );
}
