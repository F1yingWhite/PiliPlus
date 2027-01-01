import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Episode {
  String? cover;
  int? episodeId;
  int? follow;
  String? pubIndex;
  String? pubTime;
  int? seasonId;
  String? title;

  Episode({
    this.cover,
    this.episodeId,
    this.follow,
    this.pubIndex,
    this.pubTime,
    this.seasonId,
    this.title,
  });

  factory Episode.fromJson(Map<String, dynamic> json) => Episode(
    cover: safeToString(json['cover']),
    episodeId: safeToInt(json['episode_id']),
    follow: safeToInt(json['follow']),
    pubIndex: safeToString(json['pub_index']),
    pubTime: safeToString(json['pub_time']),
    seasonId: safeToInt(json['season_id']),
    title: safeToString(json['title']),
  );
}
