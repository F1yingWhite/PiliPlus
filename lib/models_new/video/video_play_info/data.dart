import 'package:PiliPlus/models_new/video/video_play_info/interaction.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle_info.dart';
import 'package:PiliPlus/models_new/video/video_play_info/view_point.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class PlayInfoData {
  int? lastPlayCid;
  SubtitleInfo? subtitle;
  List<ViewPoint>? viewPoints;
  Interaction? interaction;

  PlayInfoData({
    this.lastPlayCid,
    this.subtitle,
    this.viewPoints,
    this.interaction,
  });

  factory PlayInfoData.fromJson(Map<String, dynamic> json) => PlayInfoData(
    lastPlayCid: safeToInt(json['last_play_cid']),
    subtitle: json['subtitle'] is Map<String, dynamic>
        ? SubtitleInfo.fromJson(json['subtitle'] as Map<String, dynamic>)
        : null,
    viewPoints: json['view_points'] is List
        ? (json['view_points'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ViewPoint.fromJson)
              .toList()
        : null,
    interaction: json["interaction"] is Map<String, dynamic>
        ? Interaction.fromJson(json["interaction"] as Map<String, dynamic>)
        : null,
  );
}
