import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/models_new/video/video_detail/stat.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Arc {
  int? aid;
  String? pic;
  String? title;
  int? pubdate;
  int? duration;
  Owner? author;
  VideoStat? stat;
  Dimension? dimension;

  Arc({
    this.aid,
    this.pic,
    this.title,
    this.pubdate,
    this.duration,
    this.author,
    this.stat,
    this.dimension,
  });

  factory Arc.fromJson(Map<String, dynamic> json) => Arc(
    aid: safeToInt(json['aid']),
    pic: json['pic'] is String ? json['pic'] as String : null,
    title: json['title'] is String ? json['title'] as String : null,
    pubdate: safeToInt(json['pubdate']),
    duration: safeToInt(json['duration']),
    author: json['author'] is Map<String, dynamic>
        ? Owner.fromJson(json['author'] as Map<String, dynamic>)
        : null,
    stat: json['stat'] is Map<String, dynamic>
        ? VideoStat.fromJson(json['stat'] as Map<String, dynamic>)
        : null,
    dimension: json['dimension'] is Map<String, dynamic>
        ? Dimension.fromJson(json['dimension'] as Map<String, dynamic>)
        : null,
  );
}
