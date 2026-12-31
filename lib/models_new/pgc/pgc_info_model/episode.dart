import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart'
    show BaseEpisodeItem;
import 'package:PiliPlus/utils/parse_int.dart';

class EpisodeItem extends BaseEpisodeItem {
  Dimension? dimension;
  int? duration; // pgc: millisec , pugv: sec
  String? from;
  String? link;
  String? longTitle;
  int? pubTime;
  String? shareCopy;
  String? shareUrl;
  String? showTitle;
  int? play;

  EpisodeItem({
    super.aid,
    super.badge,
    super.bvid,
    super.cid,
    super.cover,
    this.dimension,
    this.duration,
    super.epId,
    this.from,
    super.id,
    this.link,
    this.longTitle,
    this.pubTime,
    this.shareCopy,
    this.shareUrl,
    this.showTitle,
    super.title,
    this.play,
  });

  factory EpisodeItem.fromJson(Map<String, dynamic> json) {
    final dimension = json['dimension'];
    return EpisodeItem(
      aid: safeToInt(json['aid']),
      badge: json['badge'] is String ? json['badge'] as String : null,
      bvid: json['bvid'] is String ? json['bvid'] as String : null,
      cid: safeToInt(json['cid']),
      cover: json['cover'] is String ? json['cover'] as String : null,
      dimension: dimension is Map<String, dynamic>
          ? Dimension.fromJson(dimension)
          : null,
      duration: safeToInt(json['duration']),
      epId: safeToInt(json['ep_id']),
      from: json['from'] is String ? json['from'] as String : null,
      id: safeToInt(json['id']),
      link: json['link'] is String ? json['link'] as String : null,
      longTitle: json['long_title'] is String
          ? json['long_title'] as String
          : null,
      pubTime: safeToInt(json['pub_time']) ?? safeToInt(json['release_date']),
      shareCopy: json['share_copy'] is String
          ? json['share_copy'] as String
          : null,
      shareUrl: json['share_url'] is String
          ? json['share_url'] as String
          : null,
      showTitle: json['show_title'] is String
          ? json['show_title'] as String
          : null,
      title: json['title'] is String ? json['title'] as String : null,
      play: safeToInt(json['play']),
    );
  }
}
