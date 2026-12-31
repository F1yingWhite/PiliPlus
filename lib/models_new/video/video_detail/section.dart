import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SectionItem {
  int? seasonId;
  int? id;
  String? title;
  int? type;
  List<EpisodeItem>? episodes;
  bool isReversed = false;

  SectionItem({this.seasonId, this.id, this.title, this.type, this.episodes});

  factory SectionItem.fromJson(Map<String, dynamic> json) => SectionItem(
    seasonId: safeToInt(json['season_id']),
    id: safeToInt(json['id']),
    title: json['title'] is String ? json['title'] as String : null,
    type: safeToInt(json['type']),
    episodes: json['episodes'] is List
        ? (json['episodes'] as List)
              .whereType<Map<String, dynamic>>()
              .map(EpisodeItem.fromJson)
              .toList()
        : null,
  );
}
