import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/models/search/search_esports.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/em.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

abstract class SearchNumData<T> {
  SearchNumData({
    this.numResults,
    this.list,
  });

  int? numResults;
  List<T>? list;
}

class SearchVideoData extends SearchNumData<SearchVideoItemModel> {
  SearchVideoData({
    super.numResults,
    super.list,
  });

  SearchVideoData.fromJson(Map<String, dynamic> json) {
    numResults = safeToInt(json['numResults']);
    list = json['result'] is List
        ? (json['result'] as List)
              .whereType<Map<String, dynamic>>()
              .whereNotBlocked((e) => e['mid'])
              .map(SearchVideoItemModel.fromJson)
              .toList()
        : null;
  }

  List<SearchUser>? searchUser;
  List<SearchPgcItemModel>? searchMedia;
  List<SearchActivity>? searchActivity;
  SearchEsports? searchEsports;

  SearchVideoData.fromSearchAll(Map<String, dynamic> json) {
    numResults = safeToInt(json['numResults']);
    if (json['result'] case List result when result.isNotEmpty) {
      for (final item in result) {
        if (item is! Map<String, dynamic>) continue;
        switch (item['result_type']) {
          case 'video':
            list = item['data'] is List
                ? (item['data'] as List)
                      .whereType<Map<String, dynamic>>()
                      .whereNotBlocked((e) => e['mid'])
                      .map(SearchVideoItemModel.fromJson)
                      .toList()
                : null;
          case 'bili_user':
            if (item['data'] case List users when users.isNotEmpty) {
              for (final e in users.whereType<Map<String, dynamic>>()) {
                if (!GlobalData().blackMids.contains(e['mid'])) {
                  (searchUser ??= <SearchUser>[]).add(SearchUser.fromJson(e));
                }
              }
            }
          case 'media_bangumi' || 'media_ft':
            if (item['data'] case List medias when medias.isNotEmpty) {
              (searchMedia ??= <SearchPgcItemModel>[]).addAll(
                medias
                    .whereType<Map<String, dynamic>>()
                    .map(SearchPgcItemModel.fromJson),
              );
            }
          case 'activity':
            if (item['data'] case List activities when activities.isNotEmpty) {
              for (final e in activities.whereType<Map<String, dynamic>>()) {
                if (e['url'] case final String url
                    when url.startsWith(HttpString.liveUrl)) {
                  final model = SearchActivity.fromJson(e, url);
                  (searchActivity ??= <SearchActivity>[]).add(model);
                }
              }
            }
          case 'esports':
            if (item['data'] case List esports when esports.isNotEmpty) {
              final first = esports
                  .whereType<Map<String, dynamic>>()
                  .firstOrNull;
              if (first != null) {
                try {
                  searchEsports = SearchEsports.fromJson(first);
                } catch (_) {
                  if (kDebugMode) rethrow;
                }
              }
            }
        }
      }
    }
  }
}

class SearchActivity {
  int? id;
  String? title;
  String? desc;
  String? cover;
  String url;
  int? state;
  int? status;
  String? author;

  SearchActivity({
    this.id,
    this.title,
    this.desc,
    this.cover,
    required this.url,
    this.state,
    this.status,
    this.author,
  });

  factory SearchActivity.fromJson(Map<String, dynamic> json, String url) {
    return SearchActivity(
      id: safeToInt(json['id']),
      title: json['title'] is String ? json['title'] as String : null,
      desc: json['desc'] is String ? json['desc'] as String : null,
      cover: json['cover'] is String ? json['cover'] as String : null,
      url: url,
      state: safeToInt(json['state']),
      status: safeToInt(json['status']),
      author: json['author'] is String ? json['author'] as String : null,
    );
  }
}

class SearchUser {
  int? mid;
  String? uname;
  String? usign;
  int? fans;
  int? videos;
  String? upic;
  String? verifyInfo;
  int? level;
  int? gender;
  int? isUpuser;
  int? isLive;
  int? roomId;
  List<SearchVideoItemModel>? res;
  BaseOfficialVerify? officialVerify;
  int? isSeniorMember;

  SearchUser({
    this.mid,
    this.uname,
    this.usign,
    this.fans,
    this.videos,
    this.upic,
    this.verifyInfo,
    this.level,
    this.gender,
    this.isUpuser,
    this.isLive,
    this.roomId,
    this.res,
    this.officialVerify,
    this.isSeniorMember,
  });

  factory SearchUser.fromJson(Map<String, dynamic> json) => SearchUser(
    mid: safeToInt(json['mid']),
    uname: json['uname'] is String ? json['uname'] as String : null,
    usign: json['usign'] is String ? json['usign'] as String : null,
    fans: safeToInt(json['fans']),
    videos: safeToInt(json['videos']),
    upic: json['upic'] is String ? json['upic'] as String : null,
    verifyInfo: json['verify_info'] is String
        ? json['verify_info'] as String
        : null,
    level: safeToInt(json['level']),
    gender: safeToInt(json['gender']),
    isUpuser: safeToInt(json['is_upuser']),
    isLive: safeToInt(json['is_live']),
    roomId: safeToInt(json['room_id']),
    res: json['res'] is List
        ? (json['res'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SearchVideoItemModel.fromJson)
              .toList()
        : null,
    officialVerify: json['official_verify'] is Map<String, dynamic>
        ? BaseOfficialVerify.fromJson(
            json['official_verify'] as Map<String, dynamic>,
          )
        : null,
    isSeniorMember: safeToInt(json['is_senior_member']),
  );
}

class SearchVideoItemModel extends HorizontalVideoModel {
  int? id;
  String? arcurl;
  String? tag;
  int? ctime;

  @override
  int? get seasonId => aid;

  SearchVideoItemModel.fromJson(Map<String, dynamic> json) {
    id = safeToInt(json['id']);
    arcurl = json['arcurl'] is String ? json['arcurl'] as String : null;
    aid = safeToInt(json['aid']);
    bvid = json['bvid'] is String ? json['bvid'] as String : null;
    titleList = Em.regTitle(
      json['title'] is String ? json['title'] as String : null,
    );
    title = titleList!.map((i) => i.text).join();
    desc = json['description'] is String ? json['description'] as String : null;
    cover = json['pic'] is String ? json['pic'] as String : null;
    pubdate = safeToInt(json['pubdate']);
    ctime = safeToInt(json['senddate']);
    duration = DurationUtils.parseDuration(json['duration']);
    owner = SearchOwner.fromJson(json);
    stat = SearchStat.fromJson(json);
    switch (json['type']) {
      case 'ketang':
        badge = '课堂';
        isPugv = true;
      case 'live_room':
        badge = '直播';
        isLive = true;
        roomId = safeToInt(json['roomid']);
      default:
        if (json['is_union_video'] == 1) {
          badge = '合作';
        }
    }
  }
}

class SearchStat extends BaseStat {
  // 收藏数
  int? favorite;
  // 评论数
  int? reply;

  SearchStat.fromJson(Map<String, dynamic> json) {
    view = safeToInt(json['play']);
    danmu = safeToInt(json['danmaku']);
    favorite = safeToInt(json['favorite']);
    reply = safeToInt(json['review']);
    like = safeToInt(json['like']);
  }
}

class SearchOwner extends Owner {
  SearchOwner.fromJson(Map<String, dynamic> json) {
    mid = safeToInt(json["mid"]);
    name = json["author"] is String ? json["author"] as String : null;
    face = json['upic'] is String ? json['upic'] as String : null;
  }
}

class SearchUserData extends SearchNumData<SearchUserItemModel> {
  SearchUserData({
    super.numResults,
    super.list,
  });

  SearchUserData.fromJson(Map<String, dynamic> json) {
    numResults = safeToInt(json['numResults']);
    list = json['result'] is List
        ? (json['result'] as List)
              .whereType<Map<String, dynamic>>()
              .whereNotBlocked((e) => e['mid'])
              .map<SearchUserItemModel>(SearchUserItemModel.fromJson)
              .toList()
        : null;
  }
}

class SearchUserItemModel {
  SearchUserItemModel({
    this.type,
    this.mid,
    this.uname,
    this.usign,
    this.fans,
    this.videos,
    this.upic,
    this.faceNft,
    this.faceNftType,
    this.verifyInfo,
    this.level,
    this.gender,
    this.isUpUser,
    this.isLive,
    this.roomId,
    this.officialVerify,
    this.isSeniorMember,
  });

  String? type;
  int? mid;
  String? uname;
  String? usign;
  int? fans;
  int? videos;
  String? upic;
  int? faceNft;
  int? faceNftType;
  String? verifyInfo;
  int? level;
  int? gender;
  int? isUpUser;
  int? isLive;
  int? roomId;
  BaseOfficialVerify? officialVerify;
  int? isSeniorMember;

  SearchUserItemModel.fromJson(Map<String, dynamic> json) {
    type = json['type'] is String ? json['type'] as String : null;
    mid = safeToInt(json['mid']);
    uname = json['uname'] is String ? json['uname'] as String : null;
    usign = json['usign'] is String ? json['usign'] as String : null;
    fans = safeToInt(json['fans']);
    videos = safeToInt(json['videos']);
    upic = json['upic'] is String ? json['upic'] as String : null;
    faceNft = safeToInt(json['face_nft']);
    faceNftType = safeToInt(json['face_nft_type']);
    verifyInfo = json['verify_info'] is String
        ? json['verify_info'] as String
        : null;
    level = safeToInt(json['level']);
    gender = safeToInt(json['gender']);
    isUpUser = safeToInt(json['is_upuser']);
    isLive = safeToInt(json['is_live']);
    roomId = safeToInt(json['room_id']);
    officialVerify = json['official_verify'] is Map<String, dynamic>
        ? BaseOfficialVerify.fromJson(
            json['official_verify'] as Map<String, dynamic>,
          )
        : null;
    isSeniorMember = safeToInt(json['is_senior_member']);
  }
}

class SearchLiveData extends SearchNumData<SearchLiveItemModel> {
  SearchLiveData({
    super.numResults,
    super.list,
  });

  SearchLiveData.fromJson(Map<String, dynamic> json) {
    numResults = safeToInt(json['numResults']);
    list = json['result'] is List
        ? (json['result'] as List)
              .whereType<Map<String, dynamic>>()
              .whereNotBlocked((e) => e['uid'])
              .map(SearchLiveItemModel.fromJson)
              .toList()
        : null;
  }
}

class SearchLiveItemModel {
  SearchLiveItemModel({
    this.rankOffset,
    this.uid,
    this.tags,
    this.liveTime,
    this.uname,
    this.uface,
    this.face,
    this.userCover,
    this.type,
    required this.title,
    this.cover,
    this.pic,
    this.online,
    this.rankIndex,
    this.rankScore,
    this.roomid,
    this.attentions,
    this.cateName,
  });

  int? rankOffset;
  int? uid;
  String? tags;
  String? liveTime;
  String? uname;
  String? uface;
  String? face;
  String? userCover;
  String? type;
  late List<({bool isEm, String text})> title;
  String? cover;
  String? pic;
  int? online;
  int? rankIndex;
  int? rankScore;
  int? roomid;
  int? attentions;
  String? cateName;
  Map? watchedShow;

  SearchLiveItemModel.fromJson(Map<String, dynamic> json) {
    rankOffset = safeToInt(json['rank_offset']);
    uid = safeToInt(json['uid']);
    tags = json['tags'] is String ? json['tags'] as String : null;
    liveTime = json['live_time'] is String ? json['live_time'] as String : null;
    uname = json['uname'] is String ? json['uname'] as String : null;
    uface = json['uface'] is String ? json['uface'] as String : null;
    face = uface;
    userCover = json['user_cover'] is String
        ? json['user_cover'] as String
        : null;
    type = json['type'] is String ? json['type'] as String : null;
    title = Em.regTitle(
      json['title'] is String ? json['title'] as String : null,
    );
    cover = json['cover'] is String ? json['cover'] as String : null;
    pic = cover;
    online = safeToInt(json['online']);
    rankIndex = safeToInt(json['rank_index']);
    rankScore = safeToInt(json['rank_score']);
    roomid = safeToInt(json['roomid']);
    attentions = safeToInt(json['attentions']);
    cateName = Em.regCate(
      json['cate_name'] is String ? json['cate_name'] as String : null,
    );
  }
}

class SearchPgcData extends SearchNumData<SearchPgcItemModel> {
  SearchPgcData({
    super.numResults,
    super.list,
  });

  SearchPgcData.fromJson(Map<String, dynamic> json) {
    numResults = safeToInt(json['numResults']);
    list = json['result'] is List
        ? (json['result'] as List)
              .whereType<Map<String, dynamic>>()
              .map<SearchPgcItemModel>(SearchPgcItemModel.fromJson)
              .toList()
        : null;
  }
}

class SearchPgcItemModel {
  SearchPgcItemModel({
    this.type,
    this.mediaId,
    required this.title,
    this.orgTitle,
    this.mediaType,
    this.cv,
    this.staff,
    this.seasonId,
    this.isAvid,
    this.hitEpids,
    this.seasonType,
    this.seasonTypeName,
    this.url,
    this.buttonText,
    this.isFollow,
    this.isSelection,
    this.cover,
    this.areas,
    this.styles,
    this.gotoUrl,
    this.desc,
    this.pubtime,
    this.mediaMode,
    this.mediaScore,
    this.indexShow,
  });

  String? type;
  int? mediaId;
  late List<({bool isEm, String text})> title;
  String? orgTitle;
  int? mediaType;
  String? cv;
  String? staff;
  int? seasonId;
  bool? isAvid;
  String? hitEpids;
  int? seasonType;
  String? seasonTypeName;
  String? url;
  String? buttonText;
  int? isFollow;
  int? isSelection;
  String? cover;
  String? areas;
  String? styles;
  String? gotoUrl;
  String? desc;
  int? pubtime;
  int? mediaMode;
  Map? mediaScore;
  String? indexShow;

  SearchPgcItemModel.fromJson(Map<String, dynamic> json) {
    type = json['type'] is String ? json['type'] as String : null;
    mediaId = safeToInt(json['media_id']);
    title = Em.regTitle(
      json['title'] is String ? json['title'] as String : null,
    );
    orgTitle = json['org_title'] is String ? json['org_title'] as String : null;
    mediaType = safeToInt(json['media_type']);
    cv = json['cv'] is String ? json['cv'] as String : null;
    staff = json['staff'] is String ? json['staff'] as String : null;
    seasonId = safeToInt(json['season_id']);
    isAvid = safeToBool(json['is_avid']);
    hitEpids = json['hit_epids'] is String ? json['hit_epids'] as String : null;
    seasonType = safeToInt(json['season_type']);
    seasonTypeName = json['season_type_name'] is String
        ? json['season_type_name'] as String
        : null;
    url = json['url'] is String ? json['url'] as String : null;
    buttonText = json['button_text'] is String
        ? json['button_text'] as String
        : null;
    isFollow = safeToInt(json['is_follow']);
    isSelection = safeToInt(json['is_selection']);
    cover = json['cover'] is String ? json['cover'] as String : null;
    areas = json['areas'] is String ? json['areas'] as String : null;
    styles = json['styles'] is String ? json['styles'] as String : null;
    gotoUrl = json['goto_url'] is String ? json['goto_url'] as String : null;
    desc = json['desc'] is String ? json['desc'] as String : null;
    pubtime = safeToInt(json['pubtime']);
    mediaMode = safeToInt(json['media_mode']);
    mediaScore = json['media_score'] is Map
        ? json['media_score'] as Map
        : null;
    indexShow = json['index_show'] is String
        ? json['index_show'] as String
        : null;
  }
}

class SearchArticleData extends SearchNumData<SearchArticleItemModel> {
  SearchArticleData({
    super.numResults,
    super.list,
  });

  SearchArticleData.fromJson(Map<String, dynamic> json) {
    numResults = safeToInt(json['numResults']);
    list = json['result'] is List
        ? (json['result'] as List)
              .whereType<Map<String, dynamic>>()
              .whereNotBlocked((e) => e['mid'])
              .map(SearchArticleItemModel.fromJson)
              .toList()
        : null;
  }
}

class SearchArticleItemModel {
  SearchArticleItemModel({
    this.pubTime,
    this.like,
    required this.title,
    this.subTitle,
    this.rankOffset,
    this.mid,
    this.imageUrls,
    this.id,
    this.categoryId,
    this.view,
    this.reply,
    this.desc,
    this.rankScore,
    this.type,
    this.templateId,
    this.categoryName,
  });

  int? pubTime;
  int? like;
  late List<({bool isEm, String text})> title;
  String? subTitle;
  int? rankOffset;
  int? mid;
  List<String>? imageUrls;
  int? id;
  int? categoryId;
  int? view;
  int? reply;
  String? desc;
  int? rankScore;
  String? type;
  int? templateId;
  String? categoryName;

  SearchArticleItemModel.fromJson(Map<String, dynamic> json) {
    pubTime = safeToInt(json['pub_time']);
    like = safeToInt(json['like']);
    title = Em.regTitle(
      json['title'] is String ? json['title'] as String : null,
    );
    subTitle = title.map((e) => e.text).join();
    rankOffset = safeToInt(json['rank_offset']);
    mid = safeToInt(json['mid']);
    imageUrls = json['image_urls'] is List
        ? (json['image_urls'] as List).fromCast()
        : null;
    id = safeToInt(json['id']);
    categoryId = safeToInt(json['category_id']);
    view = safeToInt(json['view']);
    reply = safeToInt(json['reply']);
    desc = json['desc'] is String ? json['desc'] as String : null;
    rankScore = safeToInt(json['rank_score']);
    type = json['type'] is String ? json['type'] as String : null;
    templateId = safeToInt(json['templateId']);
    categoryName = json['category_name'] is String
        ? json['category_name'] as String
        : null;
  }
}
