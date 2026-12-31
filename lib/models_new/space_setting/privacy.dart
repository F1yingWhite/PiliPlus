import 'package:PiliPlus/utils/parse_int.dart';

int? _parseValue(dynamic raw) =>
    raw is bool ? (raw ? 1 : 0) : safeToInt(raw);

class SpaceSettingModel {
  SpaceSettingModel({
    required this.name,
    required this.key,
    required this.value,
    this.isReverse = false,
  });

  String name;
  String key;
  int? value;
  bool isReverse;

  bool get boolVal => isReverse ? value == 0 : value == 1;
}

class Privacy {
  List<SpaceSettingModel> list1;
  List<SpaceSettingModel> list2;
  List<SpaceSettingModel> list3;

  Privacy({
    required this.list1,
    required this.list2,
    required this.list3,
  });

  factory Privacy.fromJson(Map<String, dynamic> json) => Privacy(
    list1: [
      SpaceSettingModel(
        name: '公开我的收藏',
        key: 'fav_video',
        value: _parseValue(json['fav_video']),
      ),
      SpaceSettingModel(
        name: '公开我的追番追剧',
        key: 'bangumi',
        value: _parseValue(json['bangumi']),
      ),
      SpaceSettingModel(
        name: '公开我的追漫',
        key: 'comic',
        value: _parseValue(json['comic']),
      ),
      SpaceSettingModel(
        name: '公开最近投币的视频',
        key: 'coins_video',
        value: _parseValue(json['coins_video']),
      ),
      SpaceSettingModel(
        name: '公开最近点赞的视频',
        key: 'likes_video',
        value: _parseValue(json['likes_video']),
      ),
      SpaceSettingModel(
        name: '公开最近玩过的游戏',
        key: 'played_game',
        value: _parseValue(json['played_game']),
      ),
      SpaceSettingModel(
        name: '公开拥有的粉丝装扮',
        key: 'dress_up',
        value: _parseValue(json['dress_up']),
      ),
      SpaceSettingModel(
        name: '公开我的关注列表',
        key: 'disable_following',
        value: _parseValue(json['disable_following']),
        isReverse: true,
      ),
      SpaceSettingModel(
        name: '公开我的粉丝列表',
        key: 'disable_show_fans',
        value: _parseValue(json['disable_show_fans']),
        isReverse: true,
      ),
    ],
    list2: [
      SpaceSettingModel(
        name: '公开佩戴的粉丝勋章',
        key: 'close_space_medal',
        value: _parseValue(json['close_space_medal']),
        isReverse: true,
      ),
      SpaceSettingModel(
        name: '勋章墙公开显示所有粉丝勋章',
        key: 'only_show_wearing',
        value: _parseValue(json['only_show_wearing']),
        isReverse: true,
      ),
      SpaceSettingModel(
        name: '公开学校信息',
        key: 'disable_show_school',
        value: _parseValue(json['disable_show_school']),
        isReverse: true,
      ),
    ],
    list3: [
      SpaceSettingModel(
        name: '投稿视频列表中展现直播回放',
        key: 'live_playback',
        value: _parseValue(json['live_playback']),
      ),
      SpaceSettingModel(
        name: '投稿视频列表中展现包月充电专属视频',
        key: 'charge_video',
        value: _parseValue(json['charge_video']),
      ),
      SpaceSettingModel(
        name: '投稿视频列表中展现课堂视频',
        key: 'lesson_video',
        value: _parseValue(json['lesson_video']),
      ),
    ],
  );
}
