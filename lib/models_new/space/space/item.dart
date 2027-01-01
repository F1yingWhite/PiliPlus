import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Item {
  String? title;
  String? subtitle;
  String? tname;
  String? cover;
  String? coverIcon;
  String? uri;
  String? param;
  String? goto;
  String? length;
  int? duration;
  bool? isPopular;
  bool? isSteins;
  bool? isUgcpay;
  bool? isCooperation;
  bool? isPgc;
  bool? isLivePlayback;
  bool? isPugv;
  bool? isFold;
  bool? isOneself;
  int? play;
  int? danmaku;
  int? ctime;
  int? ugcPay;
  String? author;
  bool? state;
  String? bvid;
  int? videos;
  int? firstCid;
  String? viewContent;
  int? iconType;
  String? publishTimeText;

  Item({
    this.title,
    this.subtitle,
    this.tname,
    this.cover,
    this.coverIcon,
    this.uri,
    this.param,
    this.goto,
    this.length,
    this.duration,
    this.isPopular,
    this.isSteins,
    this.isUgcpay,
    this.isCooperation,
    this.isPgc,
    this.isLivePlayback,
    this.isPugv,
    this.isFold,
    this.isOneself,
    this.play,
    this.danmaku,
    this.ctime,
    this.ugcPay,
    this.author,
    this.state,
    this.bvid,
    this.videos,
    this.firstCid,
    this.viewContent,
    this.iconType,
    this.publishTimeText,
  });

  factory Item.fromJson(Map<String, dynamic> json) => Item(
    title: safeToString(json['title']),
    subtitle: safeToString(json['subtitle']),
    tname: safeToString(json['tname']),
    cover: safeToString(json['cover']),
    coverIcon: safeToString(json['cover_icon']),
    uri: safeToString(json['uri']),
    param: safeToString(json['param']),
    goto: safeToString(json['goto']),
    length: safeToString(json['length']),
    duration: safeToInt(json['duration']),
    isPopular: safeToBool(json['is_popular']),
    isSteins: safeToBool(json['is_steins']),
    isUgcpay: safeToBool(json['is_ugcpay']),
    isCooperation: safeToBool(json['is_cooperation']),
    isPgc: safeToBool(json['is_pgc']),
    isLivePlayback: safeToBool(json['is_live_playback']),
    isPugv: safeToBool(json['is_pugv']),
    isFold: safeToBool(json['is_fold']),
    isOneself: safeToBool(json['is_oneself']),
    play: safeToInt(json['play']),
    danmaku: safeToInt(json['danmaku']),
    ctime: safeToInt(json['ctime']),
    ugcPay: safeToInt(json['ugc_pay']),
    author: safeToString(json['author']),
    state: safeToBool(json['state']),
    bvid: safeToString(json['bvid']),
    videos: safeToInt(json['videos']),
    firstCid: safeToInt(json['first_cid']),
    viewContent: safeToString(json['view_content']),
    iconType: safeToInt(json['icon_type']),
    publishTimeText: safeToString(json['publish_time_text']),
  );
}
