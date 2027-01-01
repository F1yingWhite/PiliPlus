import 'package:PiliPlus/common/style.dart' as common_style;
import 'package:PiliPlus/models/dynamics/eva3_comment.dart';
import 'package:PiliPlus/models/dynamics/eva3_opus.dart';
import 'package:PiliPlus/models/dynamics/eva3_toy.dart';
import 'package:PiliPlus/models/dynamics/eva3_user.dart';
import 'package:PiliPlus/models/dynamics/eva3_video.dart';
import 'package:PiliPlus/models/dynamics/eva3_vote.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/models/dynamics/vote_model.dart';
import 'package:PiliPlus/utils/color_utils.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:flutter/foundation.dart' show Brightness;

class ArticleContentModel {
  int? align;
  int? paraType;
  Text? text;
  Format? format;
  Line? line;
  Pic? pic;
  LinkCard? linkCard;
  Code? code;
  L1st? list;
  Text? heading;
  Blockquote? blockquote;

  ArticleContentModel.fromJson(Map<String, dynamic> json) {
    align = safeToInt(json['align']);
    paraType = safeToInt(json['para_type']);
    text = json['text'] is Map<String, dynamic>
        ? Text.fromJson(json['text'])
        : null;
    format = json['format'] is Map<String, dynamic>
        ? Format.fromJson(json['format'])
        : null;
    line = json['line'] is Map<String, dynamic>
        ? Line.fromJson(json['line'])
        : null;
    pic = json['pic'] is Map<String, dynamic>
        ? Pic.fromJson(json['pic'])
        : null;
    linkCard = json['link_card'] is Map<String, dynamic>
        ? LinkCard.fromJson(json['link_card'])
        : null;
    code = json['code'] is Map<String, dynamic>
        ? Code.fromJson(json['code'])
        : null;
    list = json['list'] is Map<String, dynamic>
        ? L1st.fromJson(json['list'])
        : null;
    heading = json['heading'] is Map<String, dynamic>
        ? Text.fromJson(json['heading'])
        : null;
    blockquote = json['blockquote'] is Map<String, dynamic>
        ? Blockquote.fromJson(json['blockquote'])
        : null;
  }
}

class Blockquote {
  List<ArticleContentModel>? children;

  Blockquote.fromJson(Map<String, dynamic> json) {
    children = json['children'] is List
        ? (json['children'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ArticleContentModel.fromJson)
              .toList()
        : null;
  }
}

class Pic {
  List<Pic>? pics;
  int? style;
  String? url;
  double? width;
  double? height;
  num? size;
  String? liveUrl;
  bool? isLongPic;
  String? comment;

  Pic.fromJson(Map<String, dynamic> json) {
    url = safeToString(json['url']);
    width = parseDimension(json['width']);
    height = parseDimension(json['height']);
    if (safeToNum(json['size']) case final size?) {
      final scaled = size * 1024;
      if (scaled.isFinite) {
        this.size = scaled;
      }
    }
    pics = json['pics'] is List
        ? (json['pics'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Pic.fromJson)
              .toList()
        : null;
    style = safeToInt(json['style']);
    liveUrl = safeToString(json['live_url']);
    if (width != null && height != null) {
      isLongPic = (height! / width!) > common_style.Style.imgMaxRatio;
    }
    comment = nonNullOrEmptyString(json['comment']);
  }
}

class Line {
  Line({
    this.pic,
  });
  Pic? pic;

  Line.fromJson(Map<String, dynamic> json) {
    pic = json['pic'] is Map<String, dynamic>
        ? Pic.fromJson(json['pic'])
        : null;
  }
}

class Format {
  Format({
    this.align,
  });
  int? align;

  Format.fromJson(Map<String, dynamic> json) {
    align = safeToInt(json['align']);
  }
}

class Text {
  Text({
    this.nodes,
  });
  List<Node>? nodes;

  Text.fromJson(Map<String, dynamic> json) {
    nodes = json['nodes'] is List
        ? (json['nodes'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Node.fromJson)
              .toList()
        : null;
  }
}

class Node {
  int? nodeType;
  Word? word;
  Link? link;
  Rich? rich;
  Formula? formula;
  String? type;

  Node.fromJson(Map<String, dynamic> json) {
    nodeType = safeToInt(json['node_type']);
    word = json['word'] is Map<String, dynamic>
        ? Word.fromJson(json['word'])
        : null;
    link = json['link'] is Map<String, dynamic>
        ? Link.fromJson(json['link'])
        : null;
    rich = json['rich'] is Map<String, dynamic>
        ? Rich.fromJson(json['rich'])
        : null;
    formula = json['formula'] is Map<String, dynamic>
        ? Formula.fromJson(json['formula'])
        : null;
    type = safeToString(json['type']);
  }
}

class Formula {
  String? latexContent;

  Formula.fromJson(Map<String, dynamic> json) {
    latexContent = safeToString(json['latex_content']);
  }
}

class Link {
  String? showText;
  String? link;
  Style? style;

  Link.fromJson(Map<String, dynamic> json) {
    showText = safeToString(json['show_text']);
    link = safeToString(json['link']);
    style = json['style'] is Map<String, dynamic>
        ? Style.fromJson(json['style'])
        : null;
  }

  double get effectiveFontSize => _fontLevel2Size(style?.fontLevel);
}

final _hexColorRegExp = RegExp(r'#([0-9a-fA-F]{6})\b');

int? _parseColor(dynamic rawColor) {
  if (rawColor is! String) return null;
  final match = _hexColorRegExp.firstMatch(rawColor);
  if (match == null) return null;
  try {
    return ColourUtils.parse2Int('#${match.group(1)}');
  } catch (_) {
    return null;
  }
}

class Word {
  String? words;
  double? fontSize;
  Style? style;
  int? color;
  int? darkColor;
  int? adaptiveColor(Brightness brightness) =>
      brightness == .dark ? darkColor ?? color : color;
  String? fontLevel;

  Word.fromJson(Map<String, dynamic> json) {
    words = safeToString(json['words']);
    if (safeToNum(json['font_size']) case final rawSize? when rawSize != 0) {
      fontSize = rawSize.toDouble();
    }
    style = json['style'] is Map<String, dynamic>
        ? Style.fromJson(json['style'])
        : null;
    color = _parseColor(json['color']);
    darkColor = _parseColor(json['dark_color']);
    fontLevel = safeToString(json['font_level']);
  }

  // font_level 映射处理：
  //   "small"   → 13px
  //   "regular" → 16px（与旧版 HTML 专栏基准一致）
  //   其余/null → 同 regular
  double get effectiveFontSize =>
      fontSize ?? _fontLevel2Size(style?.fontLevel ?? fontLevel);
}

double _fontLevel2Size(String? fontLevel) => switch (fontLevel) {
  'small' => 13.0,
  'xxLarge' => 24.0,
  _ => 16.0, // 'regular'
};

class Style {
  Style({
    this.bold,
    this.italic,
    this.strikethrough,
  });
  bool? bold;
  bool? italic;
  bool? strikethrough;
  String? fontLevel;

  double get fontSize => _fontLevel2Size(fontLevel);

  Style.fromJson(Map<String, dynamic> json) {
    bold = safeToBool(json['bold']);
    italic = safeToBool(json['italic']);
    strikethrough = safeToBool(json['strikethrough']);
    fontLevel = safeToString(json['font_level']);
  }
}

class Rich {
  Style? style;
  String? jumpUrl;
  String? origText;
  String? text;
  String? type;
  String? rid;
  Emoji? emoji;

  Rich.fromJson(Map<String, dynamic> json) {
    style = json['style'] is Map<String, dynamic>
        ? Style.fromJson(json['style'])
        : null;
    jumpUrl = safeToString(json['jump_url']);
    origText = safeToString(json['orig_text']);
    text = safeToString(json['text']);
    type = safeToString(json['type']);
    rid = safeToString(json['rid']);
    emoji = json['emoji'] is Map<String, dynamic>
        ? Emoji.fromJson(json['emoji'])
        : null;
  }
}

class Ugc {
  String? cover;
  String? descSecond;
  String? duration;
  String? headText;
  String? idStr;
  String? jumpUrl;
  bool? multiLine;
  String? title;

  Ugc.fromJson(Map<String, dynamic> json) {
    cover = safeToString(json['cover']);
    descSecond = safeToString(json['desc_second']);
    duration = safeToString(json['duration']);
    headText = safeToString(json['head_text']);
    idStr = safeToString(json['id_str']);
    jumpUrl = safeToString(json['jump_url']);
    multiLine = safeToBool(json['multi_line']);
    title = safeToString(json['title']);
  }
}

class Card {
  String? oid;
  String? type;
  Ugc? ugc;
  ItemNull? itemNull;
  Common? common;
  Live? live;
  Opus? opus;
  SimpleVoteInfo? vote;
  Music? music;
  Goods? goods;
  Eva3Video? eva3Video;
  Eva3Opus? eva3Opus;
  Eva3User? eva3User;
  Eva3Toy? eva3Toy;
  Eva3Vote? eva3Vote;
  Eva3Comment? eva3Comment;
  // archive, match, reserve, upower_lottery

  Card.fromJson(Map<String, dynamic> json) {
    oid = safeToString(json['oid']);
    type = safeToString(json['type']);
    ugc = json['ugc'] is Map<String, dynamic>
        ? Ugc.fromJson(json['ugc'])
        : null;
    itemNull = json['item_null'] is Map<String, dynamic>
        ? ItemNull.fromJson(json['item_null'])
        : null;
    common = json['common'] is Map<String, dynamic>
        ? Common.fromJson(json['common'])
        : null;
    live = json['live'] is Map<String, dynamic>
        ? Live.fromJson(json['live'])
        : null;
    opus = json['opus'] is Map<String, dynamic>
        ? Opus.fromJson(json['opus'])
        : null;
    vote = json['vote'] is Map<String, dynamic>
        ? SimpleVoteInfo.fromJson(json['vote'])
        : null;
    music = json['music'] is Map<String, dynamic>
        ? Music.fromJson(json['music'])
        : null;
    goods = json['goods'] is Map<String, dynamic>
        ? Goods.fromJson(json['goods'])
        : null;
    eva3Video = json['eva3_video'] is Map<String, dynamic>
        ? Eva3Video.fromJson(json['eva3_video'])
        : null;
    eva3Opus = json['eva3_opus'] is Map<String, dynamic>
        ? Eva3Opus.fromJson(json['eva3_opus'])
        : null;
    eva3User = json['eva3_user'] is Map<String, dynamic>
        ? Eva3User.fromJson(json['eva3_user'])
        : null;
    eva3Toy = json['eva3_toy'] is Map<String, dynamic>
        ? Eva3Toy.fromJson(json['eva3_toy'])
        : null;
    eva3Vote = json['eva3_vote'] is Map<String, dynamic>
        ? Eva3Vote.fromJson(json['eva3_vote'])
        : null;
    eva3Comment = json['eva3_comment'] is Map<String, dynamic>
        ? Eva3Comment.fromJson(json['eva3_comment'])
        : null;
  }
}

class Goods {
  String? headIcon;
  String? headText;
  String? jumpUrl;
  List<GoodsItem>? items;

  Goods.fromJson(Map<String, dynamic> json) {
    headIcon = safeToString(json['head_icon']);
    headText = safeToString(json['head_text']);
    jumpUrl = safeToString(json['jump_url']);
    items = json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(GoodsItem.fromJson)
              .toList()
        : null;
  }
}

class GoodsItem {
  String? brief;
  String? cover;
  dynamic id;
  String? jumpDesc;
  String? jumpUrl;
  String? name;
  String? price;

  GoodsItem.fromJson(Map<String, dynamic> json) {
    brief = safeToString(json['brief']);
    cover = safeToString(json['cover']);
    id = json['id'];
    jumpDesc = safeToString(json['jump_desc']);
    jumpUrl = safeToString(json['jump_url']);
    name = safeToString(json['name']);
    price = safeToString(json['price']);
  }
}

class Music {
  String? cover;
  int? id;
  String? jumpUrl;
  String? label;
  String? title;

  Music.fromJson(Map<String, dynamic> json) {
    cover = safeToString(json['cover']);
    id = safeToInt(json['id']);
    jumpUrl = safeToString(json['jump_url']);
    label = safeToString(json['label']);
    title = safeToString(json['title']);
  }
}

class Opus {
  int? authorMid;
  String? authorName;
  String? cover;
  String? jumpUrl;
  String? title;
  int? statView;

  Opus.fromJson(Map<String, dynamic> json) {
    final author = json['author'];
    if (author is Map<String, dynamic>) {
      authorMid = safeToInt(author['mid']);
      authorName = safeToString(author['name']);
    }
    cover = safeToString(json['cover']);
    jumpUrl = safeToString(json['jump_url']);
    title = safeToString(json['title']);
    final stat = json['stat'];
    if (stat is Map<String, dynamic>) {
      statView = safeToInt(stat['view']);
    }
  }
}

class Live {
  String? cover;
  String? descFirst;
  String? descSecond;
  String? title;
  String? jumpUrl;
  int? id;
  int? liveState;
  int? reserveType;
  String? badgeText;

  Live.fromJson(Map<String, dynamic> json) {
    cover = safeToString(json['cover']);
    descFirst = safeToString(json['desc_first']);
    descSecond = safeToString(json['desc_second']);
    title = safeToString(json['title']);
    jumpUrl = safeToString(json['jump_url']);
    id = safeToInt(json['id']);
    liveState = safeToInt(json['live_state']);
    reserveType = safeToInt(json['reserve_type']);
    final badge = json['badge'];
    if (badge is Map<String, dynamic>) {
      badgeText = safeToString(badge['text']);
    }
  }
}

class Common {
  Common({
    this.cover,
    this.desc,
    this.desc1,
    this.desc2,
    this.headText,
    this.idStr,
    this.jumpUrl,
    this.style,
    this.subType,
    this.title,
  });
  String? cover;
  String? desc;
  String? desc1;
  String? desc2;
  String? headText;
  String? idStr;
  String? jumpUrl;
  int? style;
  String? subType;
  String? title;
  String? titlePrefix;

  Common.fromJson(Map<String, dynamic> json) {
    cover = safeToString(json['cover']);
    desc = safeToString(json['desc']);
    desc1 = safeToString(json['desc1']);
    desc2 = safeToString(json['desc2']);
    headText = safeToString(json['head_text']);
    idStr = safeToString(json['id_str']);
    jumpUrl = safeToString(json['jump_url']);
    style = safeToInt(json['style']);
    subType = safeToString(json['sub_type']);
    title = safeToString(json['title']);
    titlePrefix = safeToString(json['title_prefix']);
  }
}

class ItemNull {
  ItemNull({
    this.icon,
    this.text,
  });
  String? icon;
  String? text;

  ItemNull.fromJson(Map<String, dynamic> json) {
    icon = safeToString(json['icon']);
    text = safeToString(json['text']);
  }
}

class LinkCard {
  LinkCard({
    this.card,
  });
  Card? card;

  LinkCard.fromJson(Map<String, dynamic> json) {
    card = json['card'] is Map<String, dynamic>
        ? Card.fromJson(json['card'])
        : null;
  }
}

class L1st {
  List<Item>? items;
  List<Child>? children;
  int? style;

  L1st.fromJson(Map<String, dynamic> json) {
    items = json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Item.fromJson)
              .toList()
        : null;
    children = json['children'] is List
        ? (json['children'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Child.fromJson)
              .toList()
        : null;
    style = safeToInt(json['style']);
  }
}

class Child {
  List<ArticleContentModel>? children;

  Child.fromJson(Map<String, dynamic> json) {
    children = json['children'] is List
        ? (json['children'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ArticleContentModel.fromJson)
              .toList()
        : null;
  }
}

class Item {
  int? level;
  int? order;
  List<Node>? nodes;

  Item.fromJson(Map<String, dynamic> json) {
    level = safeToInt(json['level']);
    order = safeToInt(json['order']);
    nodes = json['nodes'] is List
        ? (json['nodes'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Node.fromJson)
              .toList()
        : null;
  }
}

class Code {
  String? content;
  String? lang;

  Code.fromJson(Map<String, dynamic> json) {
    content = safeToString(json['content']);
    lang = safeToString(json['lang']);
  }
}
