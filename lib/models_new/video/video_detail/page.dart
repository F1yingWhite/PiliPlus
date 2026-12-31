import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Part extends BaseEpisodeItem {
  int? page;
  String? from;
  String? part;
  int? duration;
  String? vid;
  Dimension? dimension;
  int? ctime;
  String? firstFrame;

  Part({
    super.cid,
    this.page,
    this.from,
    this.part,
    this.duration,
    this.vid,
    this.dimension,
    this.ctime,
    this.firstFrame,
    super.badge,
  });

  factory Part.fromJson(Map<String, dynamic> json) => Part(
    cid: safeToInt(json['cid']),
    page: safeToInt(json['page']),
    from: json['from'] is String ? json['from'] as String : null,
    part: json['part'] is String ? json['part'] as String : null,
    duration: safeToInt(json['duration']),
    vid: json['vid'] is String ? json['vid'] as String : null,
    dimension: json['dimension'] is Map<String, dynamic>
        ? Dimension.fromJson(json['dimension'] as Map<String, dynamic>)
        : null,
    ctime: safeToInt(json['ctime']),
    firstFrame: json['first_frame'] is String
        ? json['first_frame'] as String
        : null,
    badge: json["badge"] is String ? json["badge"] as String : null,
  );
}
