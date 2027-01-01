import 'package:PiliPlus/utils/parse_bool.dart';

class SpaceTab {
  bool? archive;
  bool? article;
  bool? clip;
  bool? album;
  bool? favorite;
  bool? bangumi;
  bool? coin;
  bool? like;
  bool? community;
  bool? dynam1c;
  bool? audios;
  bool? shop;
  bool? mall;
  bool? ugcSeason;
  bool? comic;
  bool? cheese;
  bool? subComic;
  bool? activity;
  bool? series;
  bool? charging;
  bool? opus;
  bool? cheeseVideo;
  bool? brand;
  // bool? hasItem;

  SpaceTab({
    this.archive,
    this.article,
    this.clip,
    this.album,
    this.favorite,
    this.bangumi,
    this.coin,
    this.like,
    this.community,
    this.dynam1c,
    this.audios,
    this.shop,
    this.mall,
    this.ugcSeason,
    this.comic,
    this.cheese,
    this.subComic,
    this.activity,
    this.series,
    this.charging,
    this.opus,
    this.cheeseVideo,
    this.brand,
  });

  SpaceTab.fromJson(Map<String, dynamic> json) {
    archive = safeToBool(json['archive']);
    article = safeToBool(json['article']);
    clip = safeToBool(json['clip']);
    album = safeToBool(json['album']);
    favorite = safeToBool(json['favorite']);
    bangumi = safeToBool(json['bangumi']);
    coin = safeToBool(json['coin']);
    like = safeToBool(json['like']);
    community = safeToBool(json['community']);
    dynam1c = safeToBool(json['dynamic']);
    audios = safeToBool(json['audios']);
    shop = safeToBool(json['shop']);
    mall = safeToBool(json['mall']);
    ugcSeason = safeToBool(json['ugc_season']);
    comic = safeToBool(json['comic']);
    cheese = safeToBool(json['cheese']);
    subComic = safeToBool(json['sub_comic']);
    activity = safeToBool(json['activity']);
    series = safeToBool(json['series']);
    charging = safeToBool(json['charging']);
    opus = safeToBool(json['opus']);
    cheeseVideo = safeToBool(json['cheese_video']);
    brand = safeToBool(json['brand']);
    // hasItem = json.values.any((e) => e == true);
  }
}
