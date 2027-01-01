import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class VideoRelation {
  bool? attention;
  bool? favorite;
  bool? seasonFav;
  bool? like;
  bool? dislike;
  num? coin;

  VideoRelation({
    this.attention,
    this.favorite,
    this.seasonFav,
    this.like,
    this.dislike,
    this.coin,
  });

  factory VideoRelation.fromJson(Map<String, dynamic> json) => VideoRelation(
    attention: safeToBool(json['attention']),
    favorite: safeToBool(json['favorite']),
    seasonFav: safeToBool(json['season_fav']),
    like: safeToBool(json['like']),
    dislike: safeToBool(json['dislike']),
    coin: safeToNum(json['coin']),
  );
}
