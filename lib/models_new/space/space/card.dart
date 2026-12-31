import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/models_new/space/space/achieve.dart';
import 'package:PiliPlus/models_new/space/space/followings_followed_upper.dart';
import 'package:PiliPlus/models_new/space/space/level_info.dart';
import 'package:PiliPlus/models_new/space/space/likes.dart';
import 'package:PiliPlus/models_new/space/space/live_fans_wearing.dart';
import 'package:PiliPlus/models_new/space/space/official_verify.dart';
import 'package:PiliPlus/models_new/space/space/pr_info.dart';
import 'package:PiliPlus/models_new/space/space/relation.dart';
import 'package:PiliPlus/models_new/space/space/space_tag.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SpaceCard {
  String? mid;
  String? name;
  String? face;
  int? regtime;
  String? birthday;
  int? article;
  int? fans;
  int? friend;
  int? attention;
  String? sign;
  LevelInfo? levelInfo;
  Pendant? pendant;
  OfficialVerify? officialVerify;
  Vip? vip;
  int? silence;
  int? endTime;
  String? silenceUrl;
  Likes? likes;
  Achieve? achieve;
  SpaceRelation? relation;
  LiveFansWearing? liveFansWearing;
  List<SpaceTag>? spaceTag;
  SpacePrInfo? prInfo;
  FollowingsFollowedUpper? followingsFollowedUpper;
  String? medalName;

  SpaceCard({
    this.mid,
    this.name,
    this.face,
    this.regtime,
    this.birthday,
    this.article,
    this.fans,
    this.friend,
    this.attention,
    this.sign,
    this.levelInfo,
    this.pendant,
    this.officialVerify,
    this.vip,
    this.silence,
    this.endTime,
    this.silenceUrl,
    this.likes,
    this.achieve,
    this.relation,
    this.liveFansWearing,
    this.spaceTag,
    this.prInfo,
    this.followingsFollowedUpper,
  });

  factory SpaceCard.fromJson(Map<String, dynamic> json) => SpaceCard(
    mid: json['mid'] is String ? json['mid'] as String : null,
    name: json['name'] is String ? json['name'] as String : null,
    face: json['face'] is String ? json['face'] as String : null,
    regtime: safeToInt(json['regtime']),
    birthday: json['birthday'] is String ? json['birthday'] as String : null,
    article: safeToInt(json['article']),
    fans: safeToInt(json['fans']),
    friend: safeToInt(json['friend']),
    attention: safeToInt(json['attention']),
    sign: json['sign'] is String ? json['sign'] as String : null,
    levelInfo: json['level_info'] is Map<String, dynamic>
        ? LevelInfo.fromJson(json['level_info'] as Map<String, dynamic>)
        : null,
    pendant: json['pendant'] is Map<String, dynamic>
        ? Pendant.fromJson(json['pendant'] as Map<String, dynamic>)
        : null,
    officialVerify: json['official_verify'] is Map<String, dynamic>
        ? OfficialVerify.fromJson(
            json['official_verify'] as Map<String, dynamic>,
          )
        : null,
    vip: json['vip'] is Map<String, dynamic>
        ? Vip.fromJson(json['vip'] as Map<String, dynamic>)
        : null,
    silence: safeToInt(json['silence']),
    endTime: safeToInt(json['end_time']),
    silenceUrl: json['silence_url'] is String
        ? json['silence_url'] as String
        : null,
    likes: json['likes'] is Map<String, dynamic>
        ? Likes.fromJson(json['likes'] as Map<String, dynamic>)
        : null,
    achieve: json['achieve'] is Map<String, dynamic>
        ? Achieve.fromJson(json['achieve'] as Map<String, dynamic>)
        : null,
    relation: json['relation'] is Map<String, dynamic>
        ? SpaceRelation.fromJson(json['relation'] as Map<String, dynamic>)
        : null,
    liveFansWearing: json['live_fans_wearing'] is Map<String, dynamic>
        ? LiveFansWearing.fromJson(
            json['live_fans_wearing'] as Map<String, dynamic>,
          )
        : null,
    spaceTag: json['space_tag'] is List
        ? (json['space_tag'] as List)
              .whereType<Map<String, dynamic>>()
              .where((e) => const ['location', 'real_name'].contains(e['type']))
              .map(SpaceTag.fromJson)
              .toList()
        : null,
    prInfo: json['pr_info'] is Map<String, dynamic>
        ? SpacePrInfo.fromJson(json['pr_info'] as Map<String, dynamic>)
        : null,
    followingsFollowedUpper:
        json['followings_followed_upper'] is Map<String, dynamic>
        ? FollowingsFollowedUpper.fromJson(
            json['followings_followed_upper'] as Map<String, dynamic>,
          )
        : null,
  );
}
