import 'package:PiliPlus/models_new/pgc/pgc_info_model/area.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/brief.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/cooperator.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/new_ep.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/publish.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/rating.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/season.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/section.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/stat.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/up_info.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/user_status.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:collection/collection.dart';

class PgcInfoModel {
  String? actors;
  List<Area>? areas;
  String? cover;
  List<EpisodeItem>? episodes;
  String? evaluate;
  int? mediaId;
  NewEp? newEp;
  Publish? publish;
  Rating? rating;
  int? seasonId;
  String? seasonTitle;
  List<Section>? sections;
  PgcStat? stat;
  String? subtitle;
  String? title;
  int? type;
  UpInfo? upInfo;
  UserStatus? userStatus;
  List<Cooperator>? cooperators;
  Brief? brief;
  List<Season>? seasons;

  bool get hasSeasons => seasons != null && seasons!.length > 1;

  bool get hasEpisodes => episodes?.isNotEmpty ?? false;

  bool get hasEpisodesOrSeasons => hasEpisodes || hasSeasons;

  bool get hasSections => sections?.isNotEmpty ?? false;

  (EpisodeItem? episode, int? sectionIndex) findEpisode([int? epId]) {
    epId ??= userStatus?.progress?.lastEpId;

    if (epId == null) {
      var episode = episodes?.firstOrNull;
      if (episode != null) return (episode, null);
      episode = sections?.firstOrNull?.episodes?.firstOrNull;
      return (episode, 0);
    }

    if (episodes != null && episodes!.isNotEmpty) {
      final episode = episodes!.firstWhereOrNull((e) => e.epId == epId);
      if (episode != null) return (episode, null);
    }

    if (sections != null && sections!.isNotEmpty) {
      for (final (index, section) in sections!.indexed) {
        final eps = section.episodes;
        if (eps == null) continue;
        for (final episode in eps) {
          if (episode.epId == epId) {
            return (episode, index);
          }
        }
      }
    }

    var episode = episodes?.firstOrNull;
    if (episode != null) return (episode, null);
    episode = sections?.firstOrNull?.episodes?.firstOrNull;
    if (episode != null) return (episode, 0);
    return const (null, null);
  }

  PgcInfoModel({
    this.actors,
    this.areas,
    this.cover,
    this.episodes,
    this.evaluate,
    this.mediaId,
    this.newEp,
    this.publish,
    this.rating,
    this.seasonId,
    this.seasonTitle,
    this.sections,
    this.stat,
    this.subtitle,
    this.title,
    this.type,
    this.upInfo,
    this.userStatus,
    this.cooperators,
    this.brief,
    this.seasons,
  });

  factory PgcInfoModel.fromJson(Map<String, dynamic> json) => PgcInfoModel(
    actors: safeToString(json['actors']),
    areas: json['areas'] is List
        ? (json['areas'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Area.fromJson)
              .toList()
        : null,
    cover: safeToString(json['cover']),
    episodes: json['episodes'] is List
        ? (json['episodes'] as List)
              .whereType<Map<String, dynamic>>()
              .map(EpisodeItem.fromJson)
              .toList()
        : null,
    evaluate: safeToString(json['evaluate']),
    mediaId: safeToInt(json['media_id']),
    newEp: json['new_ep'] is Map<String, dynamic>
        ? NewEp.fromJson(json['new_ep'] as Map<String, dynamic>)
        : null,
    publish: json['publish'] is Map<String, dynamic>
        ? Publish.fromJson(json['publish'] as Map<String, dynamic>)
        : null,
    rating: json['rating'] is Map<String, dynamic>
        ? Rating.fromJson(json['rating'] as Map<String, dynamic>)
        : null,
    seasonId: safeToInt(json['season_id']),
    seasonTitle: safeToString(json['season_title']),
    sections: json['section'] is List
        ? (json['section'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Section.fromJson)
              .toList()
        : null,
    stat: json['stat'] is Map<String, dynamic>
        ? PgcStat.fromJson(json['stat'] as Map<String, dynamic>)
        : null,
    subtitle: safeToString(json['subtitle']),
    title: safeToString(json['title']),
    type: safeToInt(json['type']),
    upInfo: json['up_info'] is Map<String, dynamic>
        ? UpInfo.fromJson(json['up_info'] as Map<String, dynamic>)
        : null,
    userStatus: json['user_status'] is Map<String, dynamic>
        ? UserStatus.fromJson(json['user_status'] as Map<String, dynamic>)
        : null,
    cooperators: json['cooperators'] is List
        ? (json['cooperators'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Cooperator.fromJson)
              .toList()
        : null,
    brief: json['brief'] is Map<String, dynamic>
        ? Brief.fromJson(json['brief'] as Map<String, dynamic>)
        : null,
    seasons: json['seasons'] is List
        ? (json['seasons'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Season.fromJson)
              .toList()
        : null,
  );
}
