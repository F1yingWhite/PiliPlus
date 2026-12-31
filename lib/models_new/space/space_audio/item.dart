import 'package:PiliPlus/models_new/space/space_audio/statistic.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceAudioItem {
  int? id;
  int? uid;
  String? title;
  String? cover;
  int? aid;
  String? bvid;
  int? cid;
  int? ctime;
  Statistic? statistic;

  SpaceAudioItem({
    this.id,
    this.uid,
    this.title,
    this.cover,
    this.aid,
    this.bvid,
    this.cid,
    this.ctime,
    this.statistic,
  });

  factory SpaceAudioItem.fromJson(Map<String, dynamic> json) => SpaceAudioItem(
    id: safeToInt(json['id']),
    uid: safeToInt(json['uid']),
    title: json['title'] is String ? json['title'] as String : null,
    cover: json['cover'] is String ? json['cover'] as String : null,
    aid: safeToInt(json['aid']),
    bvid: json['bvid'] is String ? json['bvid'] as String : null,
    cid: safeToInt(json['cid']),
    ctime: safeToInt(json['ctime']),
    statistic: json['statistic'] is Map<String, dynamic>
        ? Statistic.fromJson(json['statistic'] as Map<String, dynamic>)
        : null,
  );
}
