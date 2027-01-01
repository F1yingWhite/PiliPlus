import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class CoinLikeArcItem {
  String? title;
  String? cover;
  String? uri;
  String? param;
  int? duration;
  bool? isSteins;
  bool? isCooperation;
  bool? isPgc;
  int? play;
  int? danmaku;
  int? ctime;

  CoinLikeArcItem({
    this.title,
    this.cover,
    this.uri,
    this.param,
    this.duration,
    this.isSteins,
    this.isCooperation,
    this.isPgc,
    this.play,
    this.danmaku,
    this.ctime,
  });

  factory CoinLikeArcItem.fromJson(Map<String, dynamic> json) =>
      CoinLikeArcItem(
        title: safeToString(json['title']),
        cover: safeToString(json['cover']),
        uri: safeToString(json['uri']),
        param: safeToString(json['param']),
        duration: safeToInt(json['duration']),
        isSteins: safeToBool(json['is_steins']),
        isCooperation: safeToBool(json['is_cooperation']),
        isPgc: safeToBool(json['is_pgc']),
        play: safeToInt(json['play']),
        danmaku: safeToInt(json['danmaku']),
        ctime: safeToInt(json['ctime']),
      );
}
