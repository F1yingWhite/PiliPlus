import 'package:PiliPlus/utils/parse_int.dart';

class SpaceSetting {
  int? channel;
  int? favVideo;
  int? coinsVideo;
  int? likesVideo;
  int? bangumi;
  int? playedGame;
  int? groups;
  int? comic;
  int? bbq;
  int? dressUp;
  int? disableFollowing;
  int? livePlayback;
  int? closeSpaceMedal;
  int? onlyShowWearing;
  int? disableShowSchool;
  int? disableShowNft;
  int? disableShowFans;
  int? chargeVideo;
  int? lessonVideo;

  SpaceSetting({
    this.channel,
    this.favVideo,
    this.coinsVideo,
    this.likesVideo,
    this.bangumi,
    this.playedGame,
    this.groups,
    this.comic,
    this.bbq,
    this.dressUp,
    this.disableFollowing,
    this.livePlayback,
    this.closeSpaceMedal,
    this.onlyShowWearing,
    this.disableShowSchool,
    this.disableShowNft,
    this.disableShowFans,
    this.chargeVideo,
    this.lessonVideo,
  });

  factory SpaceSetting.fromJson(Map<String, dynamic> json) => SpaceSetting(
    channel: safeToInt(json['channel']),
    favVideo: safeToInt(json['fav_video']),
    coinsVideo: safeToInt(json['coins_video']),
    likesVideo: safeToInt(json['likes_video']),
    bangumi: safeToInt(json['bangumi']),
    playedGame: safeToInt(json['played_game']),
    groups: safeToInt(json['groups']),
    comic: safeToInt(json['comic']),
    bbq: safeToInt(json['bbq']),
    dressUp: safeToInt(json['dress_up']),
    disableFollowing: safeToInt(json['disable_following']),
    livePlayback: safeToInt(json['live_playback']),
    closeSpaceMedal: safeToInt(json['close_space_medal']),
    onlyShowWearing: safeToInt(json['only_show_wearing']),
    disableShowSchool: safeToInt(json['disable_show_school']),
    disableShowNft: safeToInt(json['disable_show_nft']),
    disableShowFans: safeToInt(json['disable_show_fans']),
    chargeVideo: safeToInt(json['charge_video']),
    lessonVideo: safeToInt(json['lesson_video']),
  );
}
