import 'dart:convert';

import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/dynamics/article_content_model.dart';
import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/watched_show.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

int? _safeFiniteInt(dynamic value) =>
    value is num && !value.isFinite ? null : safeToInt(value);

class DynamicsDataModel {
  bool? hasMore;
  List<DynamicItemModel>? items;
  String? offset;
  int? total;
  bool? loadNext;

  static String _getMatchText(DynamicItemModel item) {
    final moduleDynamic = item.modules.moduleDynamic;
    final opus = moduleDynamic?.major?.opus;
    return (opus?.title ?? '') +
        (opus?.summary?.text ?? '') +
        (moduleDynamic?.desc?.text ?? '') +
        _getArcTitle(moduleDynamic?.major);
  }

  static String _getArcTitle(DynamicMajorModel? major) {
    final title = switch (major?.type) {
      'MAJOR_TYPE_ARCHIVE' => major?.archive?.title,
      'MAJOR_TYPE_UGC_SEASON' => major?.ugcSeason?.title,
      'MAJOR_TYPE_PGC' => major?.pgc?.title,
      'MAJOR_TYPE_COURSES' => major?.courses?.title,
      _ => null,
    };
    return title ?? '';
  }

  static RegExp _safeRegExp(String pattern) {
    if (pattern.isEmpty) return RegExp('');
    try {
      return RegExp(pattern, caseSensitive: false);
    } on FormatException {
      return RegExp('');
    }
  }

  static RegExp banWordForDyn = _safeRegExp(Pref.banWordForDyn);
  static bool enableFilter = banWordForDyn.pattern.isNotEmpty;

  static bool antiGoodsDyn = Pref.antiGoodsDyn;

  DynamicsDataModel.fromJson(
    Map<String, dynamic> json, {
    DynamicsTabType type = DynamicsTabType.all,
    Set<int>? tempBannedList,
  }) {
    hasMore = json['has_more'] is bool ? json['has_more'] as bool : null;

    final list = json['items'];
    if (list is List && list.isNotEmpty) {
      items = <DynamicItemModel>[];
      late final filterBan =
          type != DynamicsTabType.up && tempBannedList?.isNotEmpty == true;
      for (final e in list) {
        if (e is! Map<String, dynamic>) continue;
        DynamicItemModel item = DynamicItemModel.fromJson(e);
        if (antiGoodsDyn &&
            (item.orig?.modules.moduleDynamic?.additional?.type ==
                    'ADDITIONAL_TYPE_GOODS' ||
                item.modules.moduleDynamic?.additional?.type ==
                    'ADDITIONAL_TYPE_GOODS')) {
          continue;
        }
        if (enableFilter) {
          if (item.orig case final orig?) {
            if (banWordForDyn.hasMatch(_getMatchText(orig))) {
              continue;
            }
          }
          if (banWordForDyn.hasMatch(_getMatchText(item))) {
            continue;
          }
        }
        if (filterBan &&
            tempBannedList!.contains(item.modules.moduleAuthor?.mid)) {
          continue;
        }
        items!.add(item);
      }
      // filtered all
      if (items!.isEmpty) {
        loadNext = hasMore;
      }
    }

    offset = json['offset'] is String ? json['offset'] as String : null;
    total = _safeFiniteInt(json['total']);
  }
}

// 单个动态
class DynamicItemModel {
  Basic? basic;
  dynamic idStr;
  late ItemModulesModel modules;

  DynamicItemModel? orig;
  String? type;
  bool? visible;

  late bool linkFolded = false;

  // opus
  Fallback? fallback;

  DynamicItemModel.fromJson(Map<String, dynamic> json) {
    if (json['basic'] is Map<String, dynamic>) {
      basic = Basic.fromJson(json['basic'] as Map<String, dynamic>);
    }
    idStr = json['id_str'];
    modules = json['modules'] is Map<String, dynamic>
        ? ItemModulesModel.fromJson(json['modules'] as Map<String, dynamic>)
        : ItemModulesModel();
    if (json['orig'] is Map<String, dynamic>) {
      orig = DynamicItemModel.fromJson(json['orig'] as Map<String, dynamic>);
    }
    type = json['type'] is String ? json['type'] as String : null;
    visible = json['visible'] is bool ? json['visible'] as bool : null;
  }

  DynamicItemModel.fromOpusJson(Map<String, dynamic> json) {
    final item = json['item'];
    if (item is Map) {
      if (item['basic'] is Map<String, dynamic>) {
        basic = Basic.fromJson(item['basic'] as Map<String, dynamic>);
      }
      idStr = item['id_str'];
      if (item['modules'] case final List list) {
        modules = ItemModulesModel.fromOpusJson(list);
      } else {
        modules = ItemModulesModel();
      }
    } else {
      modules = ItemModulesModel();
    }

    if (json['fallback'] is Map<String, dynamic>) {
      fallback = Fallback.fromJson(json['fallback'] as Map<String, dynamic>);
    }
  }
}

class Fallback {
  String? id;

  Fallback({
    this.id,
  });

  factory Fallback.fromJson(Map<String, dynamic> json) => Fallback(
    id: json['id'] is String ? json['id'] as String : null,
  );
}

// 单个动态详情
class ItemModulesModel {
  ItemModulesModel();

  ModuleAuthorModel? moduleAuthor;
  ModuleStatModel? moduleStat;
  ModuleTag? moduleTag; // 也做opus的title用

  // 动态
  ModuleDynamicModel? moduleDynamic;
  // ModuleInterModel? moduleInter;
  ModuleInteraction? moduleInteraction;
  ModuleDispute? moduleDispute;

  // 专栏
  ModuleTop? moduleTop;
  ModuleCollection? moduleCollection;
  List<ModuleTag>? moduleExtend; // opus的tag
  List<ArticleContentModel>? moduleContent;
  ModuleBlocked? moduleBlocked;
  ModuleFold? moduleFold;
  ModuleTribee? moduleTribee;

  static bool showDynDispute = Pref.showDynDispute;
  static bool showDynInteraction = Pref.showDynInteraction;

  ItemModulesModel.fromJson(Map<String, dynamic> json) {
    moduleAuthor = json['module_author'] is Map<String, dynamic>
        ? ModuleAuthorModel.fromJson(
            json['module_author'] as Map<String, dynamic>,
          )
        : null;
    moduleDynamic = json['module_dynamic'] is Map<String, dynamic>
        ? ModuleDynamicModel.fromJson(
            json['module_dynamic'] as Map<String, dynamic>,
          )
        : null;
    moduleStat = json['module_stat'] is Map<String, dynamic>
        ? ModuleStatModel.fromJson(json['module_stat'] as Map<String, dynamic>)
        : null;
    moduleTag = json['module_tag'] is Map<String, dynamic>
        ? ModuleTag.fromJson(json['module_tag'] as Map<String, dynamic>)
        : null;
    moduleFold = json['module_fold'] is Map<String, dynamic>
        ? ModuleFold.fromJson(json['module_fold'] as Map<String, dynamic>)
        : null;
    if (showDynInteraction) {
      moduleInteraction = json['module_interaction'] is Map<String, dynamic>
          ? ModuleInteraction.fromJson(
              json['module_interaction'] as Map<String, dynamic>,
            )
          : null;
    }
    if (showDynDispute) {
      moduleDispute = json['module_dispute'] is Map<String, dynamic>
          ? ModuleDispute.fromJson(
              json['module_dispute'] as Map<String, dynamic>,
            )
          : null;
    }
  }

  ItemModulesModel.fromOpusJson(List json) {
    for (final i in json) {
      if (i is! Map<String, dynamic>) continue;
      switch (i['module_type']) {
        case 'MODULE_TYPE_TOP':
          moduleTop = i['module_top'] is Map<String, dynamic>
              ? ModuleTop.fromJson(i['module_top'] as Map<String, dynamic>)
              : null;
          break;
        case 'MODULE_TYPE_TITLE':
          moduleTag = i['module_title'] is Map<String, dynamic>
              ? ModuleTag.fromJson(i['module_title'] as Map<String, dynamic>)
              : null;
          break;
        case 'MODULE_TYPE_COLLECTION':
          moduleCollection = i['module_collection'] is Map<String, dynamic>
              ? ModuleCollection.fromJson(
                  i['module_collection'] as Map<String, dynamic>,
                )
              : null;
          break;
        case 'MODULE_TYPE_AUTHOR':
          moduleAuthor = i['module_author'] is Map<String, dynamic>
              ? ModuleAuthorModel.fromJson(
                  i['module_author'] as Map<String, dynamic>,
                )
              : null;
          break;
        case 'MODULE_TYPE_CONTENT':
          final content = i['module_content'];
          if (content is Map && content['paragraphs'] is List) {
            moduleContent = (content['paragraphs'] as List)
                .whereType<Map<String, dynamic>>()
                .map(ArticleContentModel.fromJson)
                .toList();
          }
          break;
        case 'MODULE_TYPE_BLOCKED':
          moduleBlocked = i['module_blocked'] is Map<String, dynamic>
              ? ModuleBlocked.fromJson(
                  i['module_blocked'] as Map<String, dynamic>,
                )
              : null;
          break;
        case 'MODULE_TYPE_EXTEND':
          final extend = i['module_extend'];
          if (extend is Map && extend['items'] is List) {
            moduleExtend = (extend['items'] as List)
                .whereType<Map<String, dynamic>>()
                .map(ModuleTag.fromJson)
                .toList();
          }
          break;
        case 'MODULE_TYPE_STAT':
          moduleStat = i['module_stat'] is Map<String, dynamic>
              ? ModuleStatModel.fromJson(
                  i['module_stat'] as Map<String, dynamic>,
                )
              : null;
          break;
        case 'MODULE_TYPE_TRIBEE':
          moduleTribee = i['module_tribee'] is Map<String, dynamic>
              ? ModuleTribee.fromJson(
                  i['module_tribee'] as Map<String, dynamic>,
                )
              : null;
          break;
      }
    }
  }
}

class ModuleTribee {
  List<Tribee>? items;

  ModuleTribee.fromJson(Map<String, dynamic> json) {
    items = json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Tribee.fromJson)
              .toList()
        : null;
  }
}

class Tribee {
  String? tribeeId;
  String? name;
  String? suffix;
  String? faceUrl;
  String? jumpUrl;
  String? dynCountText;
  String? latestTimeText;

  Tribee.fromJson(Map<String, dynamic> json) {
    tribeeId = json['tribee_id'] is String ? json['tribee_id'] as String : null;
    name = json['name'] is String ? json['name'] as String : null;
    suffix = json['suffix'] is String ? json['suffix'] as String : null;
    faceUrl = json['face_url'] is String ? json['face_url'] as String : null;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
    dynCountText = json['dyn_count_text'] is String
        ? json['dyn_count_text'] as String
        : null;
    latestTimeText = json['latest_time_text'] is String
        ? json['latest_time_text'] as String
        : null;
  }
}

class ModuleDispute {
  String? title;
  String? desc;
  String? jumpUrl;

  ModuleDispute.fromJson(Map<String, dynamic> json) {
    title = json['title'] is String ? json['title'] as String : null;
    desc = json['desc'] is String ? json['desc'] as String : null;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
  }
}

class ModuleInteraction {
  List<ModuleInteractionItem>? items;

  ModuleInteraction.fromJson(Map<String, dynamic> json) {
    items = json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ModuleInteractionItem.fromJson)
              .toList()
        : null;
  }
}

class ModuleInteractionItem {
  int? type;
  DynamicDescModel? desc;

  ModuleInteractionItem.fromJson(Map<String, dynamic> json) {
    type = _safeFiniteInt(json['type']);
    desc = json["desc"] is Map<String, dynamic>
        ? DynamicDescModel.fromJson(json["desc"] as Map<String, dynamic>)
        : null;
  }
}

class ModuleFold {
  List<String>? ids;
  String? statement;
  List<Owner>? users;

  ModuleFold.fromJson(Map<String, dynamic> json) {
    ids = json['ids'] is List
        ? (json['ids'] as List).whereType<String>().toList()
        : null;
    statement = json['statement'] is String
        ? json['statement'] as String
        : null;
    users = json['users'] is List
        ? (json['users'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Owner.fromJson)
              .toList()
        : null;
  }
}

class ModuleCollection {
  String? count;
  int? id;
  String? name;
  String? title;

  ModuleCollection.fromJson(Map<String, dynamic> json) {
    count = json['count'] is String ? json['count'] as String : null;
    id = _safeFiniteInt(json['id']);
    name = json['name'] is String ? json['name'] as String : null;
    title = json['title'] is String ? json['title'] as String : null;
  }
}

class ModuleTop {
  ModuleTopDisplay? display;

  ModuleTop.fromJson(Map<String, dynamic> json) {
    display = json['display'] is Map<String, dynamic>
        ? ModuleTopDisplay.fromJson(json['display'] as Map<String, dynamic>)
        : null;
  }
}

class ModuleTopDisplay {
  ModuleTopAlbum? album;

  ModuleTopDisplay.fromJson(Map<String, dynamic> json) {
    album = json['album'] is Map<String, dynamic>
        ? ModuleTopAlbum.fromJson(json['album'] as Map<String, dynamic>)
        : null;
  }
}

class ModuleTopAlbum {
  List<Pic>? pics;

  ModuleTopAlbum.fromJson(Map<String, dynamic> json) {
    pics = json['pics'] is List
        ? (json['pics'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Pic.fromJson)
              .toList()
        : null;
  }
}

class ModuleBlocked {
  BgImg? bgImg;
  int? blockedType;
  Button? button;
  String? title;
  String? hintMessage;
  BgImg? icon;

  ModuleBlocked.fromJson(Map<String, dynamic> json) {
    bgImg = json['bg_img'] is Map<String, dynamic>
        ? BgImg.fromJson(json['bg_img'] as Map<String, dynamic>)
        : null;
    blockedType = _safeFiniteInt(json['blocked_type']);
    button = json['button'] is Map<String, dynamic>
        ? Button.fromJson(json['button'] as Map<String, dynamic>)
        : null;
    title = json['title'] is String ? json['title'] as String : null;
    hintMessage = json['hint_message'] is String
        ? json['hint_message'] as String
        : null;
    icon = json['icon'] is Map<String, dynamic>
        ? BgImg.fromJson(json['icon'] as Map<String, dynamic>)
        : null;
  }
}

class Button {
  String? icon;
  String? jumpUrl;
  String? text;
  JumpStyle? jumpStyle;
  Check? check;

  Button.fromJson(Map<String, dynamic> json) {
    icon = json['icon'] is String ? json['icon'] as String : null;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
    text = json['text'] is String ? json['text'] as String : null;
    jumpStyle = json['jump_style'] is Map<String, dynamic>
        ? JumpStyle.fromJson(json['jump_style'] as Map<String, dynamic>)
        : null;
    check = json['check'] is Map<String, dynamic>
        ? Check.fromJson(json['check'] as Map<String, dynamic>)
        : null;
  }
}

class Check {
  String? text;

  Check.fromJson(Map<String, dynamic> json) {
    text = json['text'] is String ? json['text'] as String : null;
  }
}

class BgImg {
  String? imgDark;
  String? imgDay;

  BgImg.fromJson(Map<String, dynamic> json) {
    imgDark = json['img_dark'] is String ? json['img_dark'] as String : null;
    imgDay = json['img_day'] is String ? json['img_day'] as String : null;
  }
}

class Basic {
  String? commentIdStr;
  int? commentType;
  String? ridStr;

  ({int oid, int replyType})? get replyInfo {
    if (commentIdStr != null && commentType != null) {
      try {
        return (
          oid: int.parse(commentIdStr!),
          replyType: commentType!,
        );
      } catch (_) {}
    }
    return null;
  }

  Basic.fromJson(Map<String, dynamic> json) {
    commentIdStr = json['comment_id_str'] is String
        ? json['comment_id_str'] as String
        : null;
    commentType = _safeFiniteInt(json['comment_type']);
    ridStr = json['rid_str'] is String ? json['rid_str'] as String : null;
  }
}

// 单个动态详情 - 作者信息
class ModuleAuthorModel extends Avatar {
  String? pubAction;
  String? pubTime;
  int? pubTs;
  String? type;
  Decorate? decorate;
  bool? isTop;
  String? badgeText;

  ModuleAuthorModel.fromJson(Map<String, dynamic> json) : super.fromJson(json) {
    if (json['official'] is Map<String, dynamic>) {
      officialVerify ??= BaseOfficialVerify.fromJson(
        json['official'] as Map<String, dynamic>,
      ); // opus
    }
    pubAction = json['pub_action'] is String
        ? json['pub_action'] as String
        : null;
    pubTime = json['pub_time'] is String
        ? nonNullOrEmptyString(json['pub_time'] as String)
        : null;
    if (_safeFiniteInt(json['pub_ts']) case final pubTs? when pubTs > 0) {
      this.pubTs = pubTs;
    }
    type = json['type'] is String ? json['type'] as String : null;
    if (PendantAvatar.showDecorate) {
      final decorate = json['decorate'] ?? json['decoration_card'];
      if (decorate is Map<String, dynamic>) {
        this.decorate = Decorate.fromJson(decorate);
      }
    } else {
      pendant = null;
    }
    isTop = json['is_top'] is bool ? json['is_top'] as bool : null;
    final iconBadge = json['icon_badge'];
    badgeText = iconBadge is Map && iconBadge['text'] is String
        ? nonNullOrEmptyString(iconBadge['text'] as String)
        : null;
  }
}

class Decorate {
  String? cardUrl;
  Fan? fan;

  Decorate({
    this.cardUrl,
    this.fan,
  });

  factory Decorate.fromJson(Map<String, dynamic> json) => Decorate(
    cardUrl: json["card_url"] is String ? json["card_url"] as String : null,
    fan: json["fan"] is Map<String, dynamic>
        ? Fan.fromJson(json["fan"] as Map<String, dynamic>)
        : null,
  );
}

class Fan {
  String? color;
  String? numStr;

  Fan({
    this.color,
    this.numStr,
  });

  factory Fan.fromJson(Map<String, dynamic> json) => Fan(
    color: json["color"] is String ? json["color"] as String : null,
    numStr: json["num_str"] is String
        ? json["num_str"] as String
        : (json['num_desc'] is String ? json['num_desc'] as String : null),
  );
}

// 单个动态详情 - 动态信息
class ModuleDynamicModel {
  ModuleDynamicModel({
    this.additional,
    this.desc,
    this.major,
    this.topic,
  });

  DynamicAddModel? additional;
  DynamicDescModel? desc;
  DynamicMajorModel? major;
  DynamicTopicModel? topic;

  ModuleDynamicModel.fromJson(Map<String, dynamic> json) {
    additional = json['additional'] is Map<String, dynamic>
        ? DynamicAddModel.fromJson(json['additional'] as Map<String, dynamic>)
        : null;
    desc = json['desc'] is Map<String, dynamic>
        ? DynamicDescModel.fromJson(json['desc'] as Map<String, dynamic>)
        : null;
    if (json['major'] is Map<String, dynamic>) {
      major = DynamicMajorModel.fromJson(json['major'] as Map<String, dynamic>);
    }
    topic = json['topic'] is Map<String, dynamic>
        ? DynamicTopicModel.fromJson(json['topic'] as Map<String, dynamic>)
        : null;
  }
}

class DynamicAddModel {
  DynamicAddModel({
    this.type,
    this.vote,
    this.ugc,
    this.reserve,
    this.goods,
  });

  String? type;
  Vote? vote;
  Ugc? ugc;
  Reserve? reserve;
  Good? goods;
  UpowerLottery? upowerLottery;
  AddCommon? common;
  AddMatch? match;

  DynamicAddModel.fromJson(Map<String, dynamic> json) {
    type = json['type'] is String ? json['type'] as String : null;
    vote = json['vote'] is Map<String, dynamic>
        ? Vote.fromJson(json['vote'] as Map<String, dynamic>)
        : null;
    ugc = json['ugc'] is Map<String, dynamic>
        ? Ugc.fromJson(json['ugc'] as Map<String, dynamic>)
        : null;
    reserve = json['reserve'] is Map<String, dynamic>
        ? Reserve.fromJson(json['reserve'] as Map<String, dynamic>)
        : null;
    goods = json['goods'] is Map<String, dynamic>
        ? Good.fromJson(json['goods'] as Map<String, dynamic>)
        : null;
    upowerLottery = json['upower_lottery'] is Map<String, dynamic>
        ? UpowerLottery.fromJson(
            json['upower_lottery'] as Map<String, dynamic>,
          )
        : null;
    final common = json['common'];
    if (common is Map<String, dynamic> && common['sub_type'] != 'game') {
      this.common = AddCommon.fromJson(common);
    }
    match = json['match'] is Map<String, dynamic>
        ? AddMatch.fromJson(json['match'] as Map<String, dynamic>)
        : null;
  }
}

class AddMatch {
  Button? button;
  String? jumpUrl;
  MatchInfo? matchInfo;

  AddMatch({
    this.button,
    this.jumpUrl,
    this.matchInfo,
  });

  factory AddMatch.fromJson(Map<String, dynamic> json) => AddMatch(
    button: json["button"] is Map<String, dynamic>
        ? Button.fromJson(json["button"] as Map<String, dynamic>)
        : null,
    jumpUrl: json["jump_url"] is String ? json["jump_url"] as String : null,
    matchInfo: json["match_info"] is Map<String, dynamic>
        ? MatchInfo.fromJson(json["match_info"] as Map<String, dynamic>)
        : null,
  );
}

class MatchInfo {
  String? centerBottom;
  List? centerTop;
  TTeam? leftTeam;
  TTeam? rightTeam;
  dynamic subTitle;
  String? title;

  MatchInfo({
    this.centerBottom,
    this.centerTop,
    this.leftTeam,
    this.rightTeam,
    this.subTitle,
    this.title,
  });

  factory MatchInfo.fromJson(Map<String, dynamic> json) => MatchInfo(
    centerBottom: json["center_bottom"] is String
        ? json["center_bottom"] as String
        : null,
    centerTop: json["center_top"] is List ? json["center_top"] as List : null,
    leftTeam: json["left_team"] is Map<String, dynamic>
        ? TTeam.fromJson(json["left_team"] as Map<String, dynamic>)
        : null,
    rightTeam: json["right_team"] is Map<String, dynamic>
        ? TTeam.fromJson(json["right_team"] as Map<String, dynamic>)
        : null,
    subTitle: json["sub_title"],
    title: json["title"] is String ? json["title"] as String : null,
  );
}

class TTeam {
  String? name;
  String? pic;

  TTeam({
    this.name,
    this.pic,
  });

  factory TTeam.fromJson(Map<String, dynamic> json) => TTeam(
    name: json["name"] is String ? json["name"] as String : null,
    pic: json["pic"] is String ? json["pic"] as String : null,
  );
}

class AddCommon {
  Button? button;
  String? cover;
  String? desc1;
  String? desc2;
  String? jumpUrl;
  String? title;

  AddCommon({
    this.button,
    this.cover,
    this.desc1,
    this.desc2,
    this.jumpUrl,
    this.title,
  });

  factory AddCommon.fromJson(Map<String, dynamic> json) => AddCommon(
    button: json["button"] is Map<String, dynamic>
        ? Button.fromJson(json["button"] as Map<String, dynamic>)
        : null,
    cover: json["cover"] is String ? json["cover"] as String : null,
    desc1: json["desc1"] is String ? json["desc1"] as String : null,
    desc2: json["desc2"] is String ? json["desc2"] as String : null,
    jumpUrl: json["jump_url"] is String ? json["jump_url"] as String : null,
    title: json["title"] is String ? json["title"] as String : null,
  );
}

class UpowerLottery {
  Button? button;
  Desc? desc;
  Hint? hint;
  String? jumpUrl;
  String? title;

  UpowerLottery({
    this.button,
    this.desc,
    this.hint,
    this.jumpUrl,
    this.title,
  });

  factory UpowerLottery.fromJson(Map<String, dynamic> json) => UpowerLottery(
    button: json["button"] is Map<String, dynamic>
        ? Button.fromJson(json["button"] as Map<String, dynamic>)
        : null,
    desc: json["desc"] is Map<String, dynamic>
        ? Desc.fromJson(json["desc"] as Map<String, dynamic>)
        : null,
    hint: json["hint"] is Map<String, dynamic>
        ? Hint.fromJson(json["hint"] as Map<String, dynamic>)
        : null,
    jumpUrl: json["jump_url"] is String ? json["jump_url"] as String : null,
    title: json["title"] is String ? json["title"] as String : null,
  );
}

class Hint {
  String? text;

  Hint({
    this.text,
  });

  factory Hint.fromJson(Map<String, dynamic> json) => Hint(
    text: json["text"] is String ? json["text"] as String : null,
  );
}

class JumpStyle {
  String? text;

  JumpStyle({
    this.text,
  });

  factory JumpStyle.fromJson(Map<String, dynamic> json) => JumpStyle(
    text: json["text"] is String ? json["text"] as String : null,
  );
}

class Vote {
  Vote({
    this.joinNum,
    this.voteId,
    this.title,
  });

  int? joinNum;
  int? voteId;
  String? title;

  Vote.fromJson(Map<String, dynamic> json) {
    joinNum = _safeFiniteInt(json['join_num']);
    voteId = _safeFiniteInt(json['vote_id']);
    title =
        (json['title'] is String
            ? nonNullOrEmptyString(json['title'] as String)
            : null) ??
        (json['desc'] is String
            ? nonNullOrEmptyString(json['desc'] as String)
            : null);
  }
}

class Ugc {
  Ugc({
    this.cover,
    this.descSecond,
    this.jumpUrl,
    this.title,
  });

  String? cover;
  String? descSecond;
  String? jumpUrl;
  String? title;

  Ugc.fromJson(Map<String, dynamic> json) {
    cover = json['cover'] is String ? json['cover'] as String : null;
    descSecond = json['desc_second'] is String
        ? json['desc_second'] as String
        : null;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
    title = json['title'] is String ? json['title'] as String : null;
  }
}

class Reserve {
  Reserve({
    this.button,
    this.desc1,
    this.desc2,
    this.desc3,
    this.reserveTotal,
    this.rid,
    this.state,
    this.title,
  });

  ReserveBtn? button;
  Desc? desc1;
  Desc? desc2;
  Desc? desc3;
  int? reserveTotal;
  int? rid;
  int? state;
  String? title;

  Reserve.fromJson(Map<String, dynamic> json) {
    button = json['button'] is Map<String, dynamic>
        ? ReserveBtn.fromJson(json['button'] as Map<String, dynamic>)
        : null;
    desc1 = json['desc1'] is Map<String, dynamic>
        ? Desc.fromJson(json['desc1'] as Map<String, dynamic>)
        : null;
    desc2 = json['desc2'] is Map<String, dynamic>
        ? Desc.fromJson(json['desc2'] as Map<String, dynamic>)
        : null;
    desc3 = json['desc3'] is Map<String, dynamic>
        ? Desc.fromJson(json['desc3'] as Map<String, dynamic>)
        : null;
    reserveTotal = _safeFiniteInt(json['reserve_total']);
    rid = _safeFiniteInt(json['rid']);
    state = _safeFiniteInt(json['state']);
    title = json['title'] is String ? json['title'] as String : null;
  }
}

class ReserveBtn {
  ReserveBtn({
    this.status,
    this.type,
    this.checkText,
    this.uncheckText,
  });

  int? status;
  int? type;
  String? checkText;
  String? uncheckText;
  int? disable;
  String? jumpText;
  String? jumpUrl;

  ReserveBtn.fromJson(Map<String, dynamic> json) {
    status = _safeFiniteInt(json['status']);
    type = _safeFiniteInt(json['type']);
    final check = json['check'];
    final uncheck = json['uncheck'];
    final jumpStyle = json['jump_style'];
    checkText = check is Map && check['text'] is String
        ? check['text'] as String
        : '已预约';
    uncheckText = uncheck is Map && uncheck['text'] is String
        ? uncheck['text'] as String
        : '预约';
    disable = uncheck is Map ? _safeFiniteInt(uncheck['disable']) : null;
    jumpText = jumpStyle is Map && jumpStyle['text'] is String
        ? jumpStyle['text'] as String
        : null;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
  }
}

class Desc {
  Desc({
    this.text,
    this.jumpUrl,
  });

  String? text;
  String? jumpUrl;

  Desc.fromJson(Map<String, dynamic> json) {
    text = json['text'] is String ? json['text'] as String : null;
    jumpUrl = json["jump_url"] is String ? json["jump_url"] as String : null;
  }
}

class Good {
  Good({
    this.items,
  });

  List<GoodItem>? items;

  Good.fromJson(Map<String, dynamic> json) {
    items = json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(GoodItem.fromJson)
              .toList()
        : null;
  }
}

class GoodItem {
  GoodItem({
    this.cover,
    this.jumpDesc,
    this.jumpUrl,
    this.name,
    this.price,
  });

  String? cover;
  String? jumpDesc;
  String? jumpUrl;
  String? name;
  String? price;

  GoodItem.fromJson(Map<String, dynamic> json) {
    cover = json['cover'] is String ? json['cover'] as String : null;
    jumpDesc = json['jump_desc'] is String ? json['jump_desc'] as String : null;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
    name = json['name'] is String ? json['name'] as String : null;
    price = json['price'] is String ? json['price'] as String : null;
  }
}

class DynamicDescModel {
  DynamicDescModel({
    this.richTextNodes,
    this.text,
  });

  List<RichTextNodeItem>? richTextNodes;
  String? text;

  DynamicDescModel.fromJson(Map<String, dynamic> json) {
    richTextNodes = json['rich_text_nodes'] is List
        ? (json['rich_text_nodes'] as List)
              .whereType<Map<String, dynamic>>()
              .map(RichTextNodeItem.fromJson)
              .toList()
        : null;
    text = json['text'] is String ? json['text'] as String : null;
  }
}

class DynamicMajorModel {
  DynamicMajorModel({
    this.archive,
    this.ugcSeason,
    this.opus,
    this.pgc,
    this.liveRcmd,
    this.live,
    this.none,
    this.type,
    this.courses,
    this.common,
    this.music,
    this.blocked,
    this.medialist,
  });

  DynamicArchiveModel? archive;
  DynamicArchiveModel? ugcSeason;
  DynamicOpusModel? opus;
  DynamicArchiveModel? pgc;
  DynamicLiveModel? liveRcmd;
  DynamicLive2Model? live;
  DynamicNoneModel? none;
  String? type;
  DynamicArchiveModel? courses;
  Common? common;
  Common? upowerCommon;
  Music? music;
  ModuleBlocked? blocked;
  Medialist? medialist;

  SubscriptionNew? subscriptionNew;

  DynamicMajorModel.fromJson(Map<String, dynamic> json) {
    archive = json['archive'] is Map<String, dynamic>
        ? DynamicArchiveModel.fromJson(json['archive'] as Map<String, dynamic>)
        : null;
    ugcSeason = json['ugc_season'] is Map<String, dynamic>
        ? DynamicArchiveModel.fromJson(
            json['ugc_season'] as Map<String, dynamic>,
          )
        : null;
    opus = json['opus'] is Map<String, dynamic>
        ? DynamicOpusModel.fromJson(json['opus'] as Map<String, dynamic>)
        : null;
    pgc = json['pgc'] is Map<String, dynamic>
        ? DynamicArchiveModel.fromJson(json['pgc'] as Map<String, dynamic>)
        : null;
    liveRcmd = json['live_rcmd'] is Map<String, dynamic>
        ? DynamicLiveModel.fromJson(json['live_rcmd'] as Map<String, dynamic>)
        : null;
    live = json['live'] is Map<String, dynamic>
        ? DynamicLive2Model.fromJson(json['live'] as Map<String, dynamic>)
        : null;
    none = json['none'] is Map<String, dynamic>
        ? DynamicNoneModel.fromJson(json['none'] as Map<String, dynamic>)
        : null;
    type = json['type'] is String ? json['type'] as String : null;
    courses = json['courses'] is Map<String, dynamic>
        ? DynamicArchiveModel.fromJson(json['courses'] as Map<String, dynamic>)
        : null;
    common = json['common'] is Map<String, dynamic>
        ? Common.fromJson(json['common'] as Map<String, dynamic>)
        : null;
    upowerCommon = json['upower_common'] is Map<String, dynamic>
        ? Common.fromJson(json['upower_common'] as Map<String, dynamic>)
        : null;
    music = json['music'] is Map<String, dynamic>
        ? Music.fromJson(json['music'] as Map<String, dynamic>)
        : null;
    blocked = json['blocked'] is Map<String, dynamic>
        ? ModuleBlocked.fromJson(json['blocked'] as Map<String, dynamic>)
        : null;
    medialist = json['medialist'] is Map<String, dynamic>
        ? Medialist.fromJson(json['medialist'] as Map<String, dynamic>)
        : null;
    subscriptionNew = json['subscription_new'] is Map<String, dynamic>
        ? SubscriptionNew.fromJson(
            json['subscription_new'] as Map<String, dynamic>,
          )
        : null;
  }
}

class Music {
  int? id;
  String? cover;
  String? title;
  String? label;

  Music.fromJson(Map<String, dynamic> json) {
    id = _safeFiniteInt(json['id']);
    cover = json['cover'] is String ? json['cover'] as String : null;
    title = json['title'] is String ? json['title'] as String : null;
    label = json['label'] is String ? json['label'] as String : null;
  }
}

class Medialist {
  dynamic id;
  String? cover;
  String? title;
  String? subTitle;
  String? jumpUrl;
  Badge? badge;

  Medialist.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    cover = json['cover'] is String ? json['cover'] as String : null;
    title = json['title'] is String ? json['title'] as String : null;
    subTitle = json['sub_title'] is String ? json['sub_title'] as String : null;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
    badge = json['badge'] is Map<String, dynamic>
        ? Badge.fromJson(json['badge'] as Map<String, dynamic>)
        : null;
  }
}

class SubscriptionNew {
  LiveRcmd? liveRcmd;

  SubscriptionNew({
    this.liveRcmd,
  });

  factory SubscriptionNew.fromJson(Map<String, dynamic> json) =>
      SubscriptionNew(
        liveRcmd: json["live_rcmd"] is Map<String, dynamic>
            ? LiveRcmd.fromJson(json["live_rcmd"] as Map<String, dynamic>)
            : null,
      );
}

class LiveRcmd {
  LiveRcmdContent? content;

  LiveRcmd({
    this.content,
  });

  factory LiveRcmd.fromJson(Map<String, dynamic> json) {
    LiveRcmdContent? content;
    final raw = json["content"];
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          content = LiveRcmdContent.fromJson(decoded);
        }
      } catch (_) {}
    }
    return LiveRcmd(content: content);
  }
}

class LiveRcmdContent {
  LivePlayInfo? livePlayInfo;

  LiveRcmdContent({
    this.livePlayInfo,
  });

  factory LiveRcmdContent.fromJson(Map<String, dynamic> json) =>
      LiveRcmdContent(
        livePlayInfo: json["live_play_info"] is Map<String, dynamic>
            ? LivePlayInfo.fromJson(
                json["live_play_info"] as Map<String, dynamic>,
              )
            : null,
      );
}

class LivePlayInfo {
  int? roomId;
  int? liveStatus;
  String? title;
  String? cover;
  String? areaName;
  WatchedShow? watchedShow;

  LivePlayInfo({
    this.roomId,
    this.liveStatus,
    this.title,
    this.cover,
    this.areaName,
    this.watchedShow,
  });

  factory LivePlayInfo.fromJson(Map<String, dynamic> json) => LivePlayInfo(
    roomId: _safeFiniteInt(json["room_id"]),
    liveStatus: _safeFiniteInt(json["live_status"]),
    title: json["title"] is String ? json["title"] as String : null,
    cover: json["cover"] is String ? json["cover"] as String : null,
    areaName: json["area_name"] is String ? json["area_name"] as String : null,
    watchedShow: json["watched_show"] is Map<String, dynamic>
        ? WatchedShow.fromJson(json["watched_show"] as Map<String, dynamic>)
        : null,
  );
}

class DynamicTopicModel {
  DynamicTopicModel({
    this.id,
    this.name,
  });

  int? id;
  String? name;

  DynamicTopicModel.fromJson(Map<String, dynamic> json) {
    id = _safeFiniteInt(json['id']);
    name = json['name'] is String ? json['name'] as String : null;
  }
}

class DynamicArchiveModel {
  DynamicArchiveModel({
    this.id,
    this.aid,
    this.badge,
    this.bvid,
    this.cover,
    this.durationText,
    this.jumpUrl,
    this.stat,
    this.title,
    this.type,
    this.epid,
    this.seasonId,
  });

  int? id;
  int? aid;
  Badge? badge;
  String? bvid;
  String? cover;
  String? durationText;
  String? jumpUrl;
  Stat? stat;
  String? title;
  int? type;
  int? epid;
  int? seasonId;

  DynamicArchiveModel.fromJson(Map<String, dynamic> json) {
    id = _safeFiniteInt(json['id']);
    aid = _safeFiniteInt(json['aid']);
    badge = json['badge'] is Map<String, dynamic>
        ? Badge.fromJson(json['badge'] as Map<String, dynamic>)
        : null;
    bvid = json['bvid'] is String
        ? json['bvid'] as String
        : (json['epid']?.toString() ?? ' ');
    cover = json['cover'] is String ? json['cover'] as String : null;
    durationText = json['duration_text'] is String
        ? json['duration_text'] as String
        : null;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
    stat = json['stat'] is Map<String, dynamic>
        ? Stat.fromJson(json['stat'] as Map<String, dynamic>)
        : null;
    title = json['title'] is String ? json['title'] as String : null;
    type = _safeFiniteInt(json['type']);
    epid = _safeFiniteInt(json['epid']);
    seasonId = _safeFiniteInt(json['season_id']);
  }
}

class Badge {
  Badge({
    this.text,
  });

  String? text;

  Badge.fromJson(Map<String, dynamic> json) {
    final rawText = json['text'];
    text = rawText is String && rawText != '投稿视频' ? rawText : null;
  }
}

class DynamicOpusModel {
  DynamicOpusModel({
    this.pics,
    this.summary,
    this.title,
  });

  List<OpusPicModel>? pics;
  SummaryModel? summary;
  String? title;
  bool? redirect;

  static const redirectText = '全文';

  DynamicOpusModel.fromJson(Map<String, dynamic> json) {
    pics = json['pics'] is List
        ? (json['pics'] as List)
              .whereType<Map<String, dynamic>>()
              .map(OpusPicModel.fromJson)
              .toList()
        : null;
    summary = json['summary'] is Map<String, dynamic>
        ? SummaryModel.fromJson(json['summary'] as Map<String, dynamic>)
        : null;
    title = json['title'] is String ? json['title'] as String : null;
    if (json['fold_action'] case final List list when list.length == 1) {
      if (list.first == redirectText) {
        redirect = true;
      }
    }
  }
}

class SummaryModel {
  SummaryModel({
    this.richTextNodes,
    this.text,
  });

  List<RichTextNodeItem>? richTextNodes;
  String? text;

  SummaryModel.fromJson(Map<String, dynamic> json) {
    richTextNodes = json['rich_text_nodes'] is List
        ? (json['rich_text_nodes'] as List)
              .whereType<Map<String, dynamic>>()
              .map(RichTextNodeItem.fromJson)
              .toList()
        : null;
    text = json['text'] is String ? json['text'] as String : null;
  }
}

class RichTextNodeItem {
  RichTextNodeItem({
    this.emoji,
    this.origText,
    this.text,
    this.type,
    this.rid,
  });

  Emoji? emoji;
  String? origText;
  String? text;
  String? type;
  String? rid;
  List<OpusPicModel>? pics;
  List<OpusPicModel>? dynPic;
  String? jumpUrl;

  RichTextNodeItem.fromJson(Map<String, dynamic> json) {
    emoji = json['emoji'] is Map<String, dynamic>
        ? Emoji.fromJson(json['emoji'] as Map<String, dynamic>)
        : null;
    origText = json['orig_text'] is String ? json['orig_text'] as String : null;
    text = json['text'] is String ? json['text'] as String : null;
    type = json['type'] is String ? json['type'] as String : null;
    rid = json['rid'] is String ? json['rid'] as String : null;
    pics = json['pics'] is List
        ? (json['pics'] as List)
              .whereType<Map<String, dynamic>>()
              .map(OpusPicModel.fromJson)
              .toList()
        : null;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
  }
}

class Emoji {
  String? url;
  late num size;
  String? jumpUrl;

  Emoji.fromJson(Map<String, dynamic> json) {
    url =
        (json['webp_url'] is String
            ? nonNullOrEmptyString(json['webp_url'] as String)
            : null) ??
        (json['gif_url'] is String
            ? nonNullOrEmptyString(json['gif_url'] as String)
            : null) ??
        (json['icon_url'] is String
            ? nonNullOrEmptyString(json['icon_url'] as String)
            : null);
    final rawSize = json['size'];
    size = rawSize is num && rawSize.isFinite ? rawSize : 1;
    jumpUrl = json['jump_url'] is String ? json['jump_url'] as String : null;
  }
}

class DynamicNoneModel {
  DynamicNoneModel({
    this.tips,
  });

  String? tips;

  DynamicNoneModel.fromJson(Map<String, dynamic> json) {
    tips = json['tips'] is String ? json['tips'] as String : null;
  }
}

sealed class PicModel {}

class FilePicModel extends PicModel {
  String path;

  FilePicModel({
    required this.path,
  });
}

class OpusPicModel extends PicModel {
  OpusPicModel({
    this.width,
    this.height,
    this.src,
    this.url,
    this.size,
  });

  int? width;
  int? height;
  String? src;
  String? url;
  String? liveUrl;
  num? size;

  OpusPicModel.fromJson(Map<String, dynamic> json) {
    width = _safeFiniteInt(json['width']);
    height = _safeFiniteInt(json['height']);
    src = json['src'] is String ? json['src'] as String : null;
    url = json['url'] is String ? json['url'] as String : null;
    liveUrl = json['live_url'] is String ? json['live_url'] as String : null;
    final rawSize = json['size'];
    size = rawSize is num && rawSize.isFinite ? rawSize : null;
  }

  Map<String, dynamic> toJson() => {
    'img_width': width,
    'img_height': height,
    'img_size': size,
    'img_src': url,
  };
}

class DynamicLiveModel {
  int? roomId;
  int? liveStatus;
  String? cover;
  String? areaName;
  String? title;
  WatchedShow? watchedShow;

  DynamicLiveModel.fromJson(Map<String, dynamic> json) {
    final content = json['content'];
    if (content is String && content.isNotEmpty) {
      try {
        final decoded = jsonDecode(content);
        if (decoded is Map && decoded['live_play_info'] is Map) {
          final livePlayInfo = decoded['live_play_info'] as Map;
          roomId = _safeFiniteInt(livePlayInfo['room_id']);
          liveStatus = _safeFiniteInt(livePlayInfo['live_status']);
          cover = livePlayInfo['cover'] is String
              ? livePlayInfo['cover'] as String
              : null;
          areaName = livePlayInfo['area_name'] is String
              ? livePlayInfo['area_name'] as String
              : null;
          title = livePlayInfo['title'] is String
              ? livePlayInfo['title'] as String
              : null;
          watchedShow = livePlayInfo['watched_show'] is Map<String, dynamic>
              ? WatchedShow.fromJson(
                  livePlayInfo['watched_show'] as Map<String, dynamic>,
                )
              : null;
        }
      } catch (_) {}
    }
  }
}

class DynamicLive2Model {
  DynamicLive2Model({
    this.badge,
    this.cover,
    this.descFirst,
    this.id,
    this.liveState,
    this.title,
  });

  Badge? badge;
  String? cover;
  String? descFirst;
  int? id;
  int? liveState;
  String? title;

  DynamicLive2Model.fromJson(Map<String, dynamic> json) {
    badge = json['badge'] is Map<String, dynamic>
        ? Badge.fromJson(json['badge'] as Map<String, dynamic>)
        : null;
    cover = json['cover'] is String ? json['cover'] as String : null;
    descFirst = json['desc_first'] is String
        ? json['desc_first'] as String
        : null;
    id = _safeFiniteInt(json['id']);
    liveState = _safeFiniteInt(json['live_state']);
    title = json['title'] is String ? json['title'] as String : null;
  }
}

class ModuleTag {
  ModuleTag({
    this.text,
  });

  String? text;

  ModuleTag.fromJson(Map<String, dynamic> json) {
    text = json['text'] is String
        ? nonNullOrEmptyString(json['text'] as String)
        : null;
  }
}

// 动态状态 转发、评论、点赞
class ModuleStatModel {
  ModuleStatModel({
    this.comment,
    this.forward,
    this.like,
    this.favorite,
  });

  DynamicStat? comment;
  DynamicStat? forward;
  DynamicStat? like;
  DynamicStat? favorite;

  ModuleStatModel.fromJson(Map<String, dynamic> json) {
    comment = json['comment'] is Map<String, dynamic>
        ? DynamicStat.fromJson(json['comment'] as Map<String, dynamic>)
        : null;
    forward = json['forward'] is Map<String, dynamic>
        ? DynamicStat.fromJson(json['forward'] as Map<String, dynamic>)
        : null;
    like = json['like'] is Map<String, dynamic>
        ? DynamicStat.fromJson(json['like'] as Map<String, dynamic>)
        : null;
    if (json['favorite'] is Map<String, dynamic>) {
      favorite = DynamicStat.fromJson(json['favorite'] as Map<String, dynamic>);
    }
  }
}

// 动态状态
class DynamicStat {
  DynamicStat({
    this.count,
    this.status,
  });

  int? count;
  bool? status;

  DynamicStat.fromJson(Map<String, dynamic> json) {
    if (_safeFiniteInt(json['count']) case final count? when count >= 0) {
      this.count = count;
    }
    status = safeToBool(json['status'], () => 'STATE_LIKE');
  }
}

class Stat {
  Stat({
    this.danmu,
    this.play,
  });

  String? danmu;
  String? play;

  Stat.fromJson(Map<String, dynamic> json) {
    danmu = json['danmaku'] is String ? json['danmaku'] as String : null;
    play = json['play'] is String ? json['play'] as String : null;
  }
}
