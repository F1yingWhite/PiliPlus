import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Season {
  int? mediaId;
  int? seasonId;
  String? seasonTitle;

  Season({
    this.mediaId,
    this.seasonId,
    this.seasonTitle,
  });

  factory Season.fromJson(Map<String, dynamic> json) => Season(
    mediaId: safeToInt(json['media_id']),
    seasonId: safeToInt(json['season_id']),
    seasonTitle: safeToString(json['season_title']),
  );
}
