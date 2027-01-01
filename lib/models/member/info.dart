import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/watched_show.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class MemberInfoModel {
  MemberInfoModel({
    this.mid,
    this.name,
    this.sex,
    this.face,
    this.sign,
    this.level,
    this.isFollowed,
    this.topPhoto,
    this.official,
    this.vip,
    this.liveRoom,
    this.isSeniorMember,
  });

  int? mid;
  String? name;
  String? sex;
  String? face;
  String? sign;
  int? level;
  bool? isFollowed;
  String? topPhoto;
  BaseOfficialVerify? official;
  Vip? vip;
  LiveRoom? liveRoom;
  int? isSeniorMember;

  MemberInfoModel.fromJson(Map<String, dynamic> json) {
    mid = safeToInt(json['mid']);
    name = safeToString(json['name']);
    sex = safeToString(json['sex']);
    face = safeToString(json['face']);
    sign = safeToString(json['sign']);
    level = safeToInt(json['level']);
    isFollowed = safeToBool(json['is_followed']);
    topPhoto = safeToString(json['top_photo']);
    official = json['official'] is Map<String, dynamic>
        ? BaseOfficialVerify.fromJson(json['official'])
        : null;
    vip = json['vip'] is Map<String, dynamic>
        ? Vip.fromJson(json['vip'])
        : null;
    liveRoom = json['live_room'] is Map<String, dynamic>
        ? LiveRoom.fromJson(json['live_room'])
        : null;
    isSeniorMember = safeToInt(json['is_senior_member']);
  }
}

class LiveRoom {
  LiveRoom({
    this.roomStatus,
    this.liveStatus,
    this.url,
    this.title,
    this.cover,
    this.roomId,
    this.roundStatus,
    this.watchedShow,
  });

  int? roomStatus;
  int? liveStatus;
  String? url;
  String? title;
  String? cover;
  int? roomId;
  int? roundStatus;
  WatchedShow? watchedShow;

  LiveRoom.fromJson(Map<String, dynamic> json) {
    roomStatus = safeToInt(json['roomStatus']);
    liveStatus = safeToInt(json['liveStatus']);
    url = safeToString(json['url']);
    title = safeToString(json['title']);
    cover = safeToString(json['cover']);
    roomId = safeToInt(json['roomid']);
    roundStatus = safeToInt(json['roundStatus']);
    watchedShow = json['watched_show'] is Map<String, dynamic>
        ? WatchedShow.fromJson(json['watched_show'])
        : null;
  }
}
