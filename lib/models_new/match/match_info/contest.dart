import 'package:PiliPlus/models_new/match/match_info/season.dart';
import 'package:PiliPlus/models_new/match/match_info/team.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class MatchContest {
  int? id;
  String? gameStage;
  int? stime;
  int? homeScore;
  int? awayScore;
  int? liveRoom;
  MatchSeason? season;
  MatchTeam? homeTeam;
  MatchTeam? awayTeam;
  int? contestStatus;
  String? playback;

  MatchContest({
    this.id,
    this.gameStage,
    this.stime,
    this.homeScore,
    this.awayScore,
    this.liveRoom,
    this.season,
    this.homeTeam,
    this.awayTeam,
    this.contestStatus,
    this.playback,
  });

  static int? _safeFiniteInt(dynamic value) =>
      value is num && !value.isFinite ? null : safeToInt(value);

  factory MatchContest.fromJson(Map<String, dynamic> json) => MatchContest(
    gameStage: json['game_stage'] is String
        ? nonNullOrEmptyString(json['game_stage'] as String)
        : null,
    stime: _safeFiniteInt(json['stime']),
    homeScore: _safeFiniteInt(json['home_score']),
    awayScore: _safeFiniteInt(json['away_score']),
    liveRoom: _safeFiniteInt(json['live_room']),
    season: json['season'] is Map<String, dynamic>
        ? MatchSeason.fromJson(json['season'] as Map<String, dynamic>)
        : null,
    homeTeam: json['home_team'] is Map<String, dynamic>
        ? MatchTeam.fromJson(json['home_team'] as Map<String, dynamic>)
        : null,
    awayTeam: json['away_team'] is Map<String, dynamic>
        ? MatchTeam.fromJson(json['away_team'] as Map<String, dynamic>)
        : null,
    contestStatus: _safeFiniteInt(json['contest_status']),
    playback: json['playback'] is String ? json['playback'] as String : null,
  );

  factory MatchContest.fromSearch(Map<String, dynamic> json) => MatchContest(
    id: _safeFiniteInt(json['ID']),
    gameStage: json['gameStage'] is String
        ? nonNullOrEmptyString(json['gameStage'] as String)
        : null,
    stime: _safeFiniteInt(json['stime']),
    homeScore: _safeFiniteInt(json['homeScore']),
    awayScore: _safeFiniteInt(json['awayScore']),
    liveRoom: _safeFiniteInt(json['liveRoom']),
    season: json['season'] is Map<String, dynamic>
        ? MatchSeason.fromJson(json['season'] as Map<String, dynamic>)
        : null,
    homeTeam: json['homeTeam'] is Map<String, dynamic>
        ? MatchTeam.fromJson(json['homeTeam'] as Map<String, dynamic>)
        : null,
    awayTeam: json['awayTeam'] is Map<String, dynamic>
        ? MatchTeam.fromJson(json['awayTeam'] as Map<String, dynamic>)
        : null,
    contestStatus: _safeFiniteInt(json['contestStatus']),
    playback: json['playback'] is String ? json['playback'] as String : null,
  );
}
