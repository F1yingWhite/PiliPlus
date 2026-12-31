import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/utils/parse_int.dart';

int? _safeFiniteInt(dynamic value) =>
    value is num && !value.isFinite ? null : safeToInt(value);

class MusicDetail {
  MusicDetail({
    required this.musicTitle,
    required this.originArtist,
    required this.originArtistList,
    required this.mvAid,
    required this.mvCid,
    required this.mvBvid,
    required this.mvCover,
    required this.wishListen,
    required this.wishCount,
    required this.musicSource,
    required this.album,
    required this.artistsList,
    required this.listenPv,
    required this.achievement,
    required this.hotSongHeat,
    required this.musicComment,
    required this.musicRelation,
    required this.musicPublish,
  });

  final String? musicTitle;
  final String? originArtist;
  final String? originArtistList;
  final int? mvAid;
  final int mvCid;
  final String? mvBvid;
  final String? mvCover;
  bool? wishListen;
  int? wishCount;
  final String? musicSource;
  final String? album;
  final List<Artist>? artistsList;
  final int? listenPv;
  final List<String> achievement;
  final HotSongHeat? hotSongHeat;
  final MusicComment? musicComment;
  final int? musicRelation;
  final String? musicPublish;

  factory MusicDetail.fromJson(Map<String, dynamic> json) {
    return MusicDetail(
      musicTitle: json["music_title"] is String
          ? json["music_title"] as String
          : null,
      originArtist: json["origin_artist"] is String
          ? json["origin_artist"] as String
          : null,
      originArtistList: json["origin_artist_list"] is String
          ? json["origin_artist_list"] as String
          : null,
      mvAid: _safeFiniteInt(json["mv_aid"]),
      mvCid: _safeFiniteInt(json["mv_cid"]) ?? 0,
      mvBvid: json["mv_bvid"] is String ? json["mv_bvid"] as String : null,
      mvCover: json["mv_cover"] is String ? json["mv_cover"] as String : null,
      wishListen: json["wish_listen"] is bool
          ? json["wish_listen"] as bool
          : null,
      wishCount: _safeFiniteInt(json["wish_count"]),
      musicSource: json["music_source"] is String
          ? json["music_source"] as String
          : null,
      album: json["album"] is String ? json["album"] as String : null,
      artistsList: json["artists_list"] is List
          ? (json["artists_list"] as List)
                .whereType<Map<String, dynamic>>()
                .map(Artist.fromJson)
                .toList()
          : null,
      listenPv: _safeFiniteInt(json["listen_pv"]),
      achievement: <String>[
        if (json["achievement"] is List)
          ...(json["achievement"] as List).whereType<String>(),
        if (json["music_rank"] is String) json["music_rank"] as String,
        if (json["recreation_rank"] is String)
          json["recreation_rank"] as String,
      ],
      hotSongHeat: json["hot_song_heat"] is Map<String, dynamic>
          ? HotSongHeat.fromJson(json["hot_song_heat"] as Map<String, dynamic>)
          : null,
      musicComment: json["music_comment"] is Map<String, dynamic>
          ? MusicComment.fromJson(
              json["music_comment"] as Map<String, dynamic>,
            )
          : null,
      musicRelation: _safeFiniteInt(json["music_relation"]),
      musicPublish: json["music_publish"] is String
          ? json["music_publish"] as String
          : null,
    );
  }
}

class Artist extends Owner {
  String? identity;

  Artist.fromJson(Map<String, dynamic> json) : super.fromJson(json) {
    identity = json["identity"] is String ? json["identity"] as String : null;
  }
}

class HotSongHeat {
  HotSongHeat({
    required this.lastHeat,
    required this.songHeat,
  });

  final int? lastHeat;
  final List<SongHeat>? songHeat;

  factory HotSongHeat.fromJson(Map<String, dynamic> json) {
    return HotSongHeat(
      lastHeat: _safeFiniteInt(json["last_heat"]),
      songHeat: json["song_heat"] is List
          ? (json["song_heat"] as List).reversed
                .whereType<Map<String, dynamic>>()
                .map(SongHeat.fromJson)
                .toList()
          : null,
    );
  }
}

class SongHeat {
  SongHeat({
    required this.date,
    required this.heat,
  });

  final int date;
  final int heat;

  factory SongHeat.fromJson(Map<String, dynamic> json) {
    return SongHeat(
      date: _safeFiniteInt(json["date"]) ?? 0,
      heat: _safeFiniteInt(json["heat"]) ?? 0,
    );
  }
}

class MusicComment {
  MusicComment({
    required this.nums,
    required this.oid,
    required this.pageType,
  });

  final int? nums;
  final int? oid;
  final int? pageType;

  factory MusicComment.fromJson(Map<String, dynamic> json) {
    return MusicComment(
      nums: _safeFiniteInt(json["nums"]),
      oid: _safeFiniteInt(json["oid"]),
      pageType: _safeFiniteInt(json["page_type"]),
    );
  }
}
