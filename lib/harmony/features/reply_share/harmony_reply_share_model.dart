import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    as grpc_reply;
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/models_new/reply/reply.dart' show ReplyItemModel;
import 'package:material_ui/material_ui.dart';

/// Multi-theme poster presets for [HarmonyReplyShareCard].
enum HarmonyReplyShareTheme {
  /// Signature `biliharmony` crisp white editorial poster card (`ReplyShareCard.ets`).
  editorialLight,

  /// HarmonyOS OLED charcoal card for dark-mode sharing.
  obsidianDark,

  /// Warm print-paper editorial poster.
  warmPaper,

  /// Subtle Bilibili sakura-tinted editorial poster.
  sakuraMist,
}

extension HarmonyReplyShareThemeMeta on HarmonyReplyShareTheme {
  String get label {
    switch (this) {
      case HarmonyReplyShareTheme.editorialLight:
        return '经典白底';
      case HarmonyReplyShareTheme.obsidianDark:
        return '深邃墨黑';
      case HarmonyReplyShareTheme.warmPaper:
        return '暖纸编辑';
      case HarmonyReplyShareTheme.sakuraMist:
        return '樱粉微光';
    }
  }

  HarmonyReplySharePalette get palette {
    switch (this) {
      case HarmonyReplyShareTheme.editorialLight:
        return const HarmonyReplySharePalette(
          cardBg: Color(0xFFFFFFFF),
          cardBorder: Color(0x0D0F172A),
          avatarBorder: Color(0x140F172A),
          primaryText: Color(0xFF14171F),
          secondaryText: Color(0xFF3B424D),
          mutedText: Color(0xFF858D99),
          sourceBg: Color(0xFFF4F6FA),
          sourceBorder: Color(0x0D0F172A),
          sourceSubText: Color(0xFF5C6470),
          upPillBg: Color(0x0F0F172A),
          linkColor: Color(0xFF0077B6),
          brandAccent: HarmonyColorUtil.brandPink,
          brandTintBg: Color(0x1AFB7299),
          brandTintBorder: Color(0x33FB7299),
          divider: Color(0x0D0F172A),
          qrFrameBg: Color(0xFFFFFFFF),
          qrFrameBorder: Color(0x140F172A),
          qrColor: Color(0xFF14171F),
          attachmentSlotBg: Color(0xFFF4F6FA),
        );
      case HarmonyReplyShareTheme.obsidianDark:
        return const HarmonyReplySharePalette(
          cardBg: Color(0xFF16171B),
          cardBorder: Color(0x14FFFFFF),
          avatarBorder: Color(0x26FFFFFF),
          primaryText: Color(0xFFF2F4F8),
          secondaryText: Color(0xFFD1D7E2),
          mutedText: Color(0xFF8A94A6),
          sourceBg: Color(0xFF24262D),
          sourceBorder: Color(0x14FFFFFF),
          sourceSubText: Color(0xFFB4BCC8),
          upPillBg: Color(0x1FFFFFFF),
          linkColor: Color(0xFF5BC0FF),
          brandAccent: HarmonyColorUtil.brandPink,
          brandTintBg: Color(0x26FB7299),
          brandTintBorder: Color(0x4DFB7299),
          divider: Color(0x16FFFFFF),
          qrFrameBg: Color(0xFFFFFFFF),
          qrFrameBorder: Color(0x24FFFFFF),
          qrColor: Color(0xFF14171F),
          attachmentSlotBg: Color(0xFF20232B),
        );
      case HarmonyReplyShareTheme.warmPaper:
        return const HarmonyReplySharePalette(
          cardBg: Color(0xFFFAF6EF),
          cardBorder: Color(0x142B2118),
          avatarBorder: Color(0x1A2B2118),
          primaryText: Color(0xFF231F1A),
          secondaryText: Color(0xFF4A433A),
          mutedText: Color(0xFF857B6E),
          sourceBg: Color(0xFFF1EAE0),
          sourceBorder: Color(0x122B2118),
          sourceSubText: Color(0xFF665D52),
          upPillBg: Color(0x122B2118),
          linkColor: Color(0xFF0E6BA8),
          brandAccent: HarmonyColorUtil.brandPink,
          brandTintBg: Color(0x1AFB7299),
          brandTintBorder: Color(0x33FB7299),
          divider: Color(0x122B2118),
          qrFrameBg: Color(0xFFFFFFFF),
          qrFrameBorder: Color(0x142B2118),
          qrColor: Color(0xFF231F1A),
          attachmentSlotBg: Color(0xFFF1EAE0),
        );
      case HarmonyReplyShareTheme.sakuraMist:
        return const HarmonyReplySharePalette(
          cardBg: Color(0xFFFFF7FA),
          cardBorder: Color(0x1FFB7299),
          avatarBorder: Color(0x33FB7299),
          primaryText: Color(0xFF1C1519),
          secondaryText: Color(0xFF473740),
          mutedText: Color(0xFF8B7580),
          sourceBg: Color(0xFFFCEBF1),
          sourceBorder: Color(0x1AFB7299),
          sourceSubText: Color(0xFF6C5662),
          upPillBg: Color(0x14FB7299),
          linkColor: Color(0xFF0077B6),
          brandAccent: HarmonyColorUtil.brandPink,
          brandTintBg: Color(0x1FFB7299),
          brandTintBorder: Color(0x40FB7299),
          divider: Color(0x1AFB7299),
          qrFrameBg: Color(0xFFFFFFFF),
          qrFrameBorder: Color(0x26FB7299),
          qrColor: Color(0xFF1C1519),
          attachmentSlotBg: Color(0xFFFCEBF1),
        );
    }
  }
}

@immutable
class HarmonyReplySharePalette {
  const HarmonyReplySharePalette({
    required this.cardBg,
    required this.cardBorder,
    required this.avatarBorder,
    required this.primaryText,
    required this.secondaryText,
    required this.mutedText,
    required this.sourceBg,
    required this.sourceBorder,
    required this.sourceSubText,
    required this.upPillBg,
    required this.linkColor,
    required this.brandAccent,
    required this.brandTintBg,
    required this.brandTintBorder,
    required this.divider,
    required this.qrFrameBg,
    required this.qrFrameBorder,
    required this.qrColor,
    required this.attachmentSlotBg,
  });

  final Color cardBg;
  final Color cardBorder;
  final Color avatarBorder;
  final Color primaryText;
  final Color secondaryText;
  final Color mutedText;
  final Color sourceBg;
  final Color sourceBorder;
  final Color sourceSubText;
  final Color upPillBg;
  final Color linkColor;
  final Color brandAccent;
  final Color brandTintBg;
  final Color brandTintBorder;
  final Color divider;
  final Color qrFrameBg;
  final Color qrFrameBorder;
  final Color qrColor;
  final Color attachmentSlotBg;
}

@immutable
class HarmonyReplyEmote {
  const HarmonyReplyEmote({
    required this.text,
    required this.url,
    this.size = 1,
  });

  final String text;
  final String url;

  /// `1` = inline small emote (`18vp`), `> 1` = large emote (`30vp`).
  final int size;
}

@immutable
class HarmonyReplyJump {
  const HarmonyReplyJump({required this.label, required this.url});

  final String label;
  final String url;
}

@immutable
class HarmonyReplyMention {
  const HarmonyReplyMention({required this.label, required this.mid});

  final String label;
  final int mid;
}

/// Parsed rich-text segment for [HarmonyReplyShareCard] (mirrors `ReplyRenderPart`).
@immutable
class HarmonyReplyPart {
  const HarmonyReplyPart({
    this.text = '',
    this.imageUrl = '',
    this.imageLabel = '',
    this.imageSize = 1,
    this.linked = false,
  });

  final String text;
  final String imageUrl;
  final String imageLabel;
  final int imageSize;
  final bool linked;

  bool get isImage => imageUrl.isNotEmpty;
}

/// Decoupled, immutable data model for the HarmonyOS Reply Share feature.
///
/// Adapts cleanly from PiliPlus's gRPC `ReplyInfo`, REST `ReplyItemModel`, or
/// direct fields without tightly coupling UI rendering to upstream protobuf
/// internals.
@immutable
class HarmonyReplyShareData {
  const HarmonyReplyShareData({
    required this.rpid,
    required this.oid,
    required this.type,
    required this.mid,
    required this.uname,
    required this.avatar,
    required this.content,
    this.rootId = 0,
    this.ctime = 0,
    this.likeCount = 0,
    this.isUpAuthor = false,
    this.upLiked = false,
    this.location = '',
    this.timeDesc = '',
    this.emotes = const <HarmonyReplyEmote>[],
    this.pictures = const <String>[],
    this.mentions = const <HarmonyReplyMention>[],
    this.jumps = const <HarmonyReplyJump>[],
    this.shareLink = 'https://www.bilibili.com',
    this.sourceCover = '',
    this.sourceTitle = '',
    this.sourceUpName = '',
    this.scanHint = '扫码查看原评论',
    this.pageNumber = 1,
    this.pageTotal = 1,
  });

  /// Adapts from PiliPlus's gRPC [grpc_reply.ReplyInfo].
  factory HarmonyReplyShareData.fromReplyInfo(
    grpc_reply.ReplyInfo reply, {
    int? upMid,
    String sourceCover = '',
    String sourceTitle = '',
    String sourceUpName = '',
    String? shareLink,
    String scanHint = '扫码查看原评论',
  }) {
    final rpid = reply.id.toInt();
    final oid = reply.oid.toInt();
    final type = reply.type.toInt();
    final mid = reply.mid.toInt();
    final rootId = reply.hasRoot() ? reply.root.toInt() : 0;

    final memberName = reply.member.name.isNotEmpty
        ? reply.member.name
        : reply.memberV2.basic.name;
    final memberFace = reply.member.face.isNotEmpty
        ? reply.member.face
        : reply.memberV2.basic.face;

    final emotes = <HarmonyReplyEmote>[];
    reply.content.emotes.forEach((String key, grpc_reply.Emote emote) {
      final rawUrl = emote.url.isNotEmpty
          ? emote.url
          : (emote.webpUrl.isNotEmpty ? emote.webpUrl : emote.gifUrl);
      if (key.isNotEmpty && rawUrl.isNotEmpty) {
        emotes.add(
          HarmonyReplyEmote(
            text: key,
            url: _normalizeHttps(rawUrl),
            size: emote.size.toInt() > 1 ? 2 : 1,
          ),
        );
      }
    });

    final pictures = <String>[
      for (final pic in reply.content.pictures)
        if (pic.imgSrc.isNotEmpty) _normalizeHttps(pic.imgSrc),
    ];

    final mentions = <HarmonyReplyMention>[];
    reply.content.atNameToMid.forEach((String name, dynamic targetMid) {
      if (name.isNotEmpty) {
        final label = name.startsWith('@') ? name : '@$name';
        final parsedMid = targetMid is int
            ? targetMid
            : int.tryParse(targetMid.toString()) ?? 0;
        mentions.add(HarmonyReplyMention(label: label, mid: parsedMid));
      }
    });

    final jumps = <HarmonyReplyJump>[];
    reply.content.urls.forEach((String key, grpc_reply.Url url) {
      final label = url.title.isNotEmpty ? url.title : key;
      final target = url.pcUrl.isNotEmpty
          ? url.pcUrl
          : (url.appUrlSchema.isNotEmpty ? url.appUrlSchema : key);
      if (label.isNotEmpty && target.isNotEmpty) {
        jumps.add(HarmonyReplyJump(label: label, url: target));
      }
    });

    final resolvedLink = (shareLink != null && shareLink.isNotEmpty)
        ? shareLink
        : buildBilibiliReplyLink(
            oid: oid,
            type: type,
            rpid: rpid,
            rootId: rootId,
          );

    return HarmonyReplyShareData(
      rpid: rpid,
      oid: oid,
      type: type,
      mid: mid,
      rootId: rootId,
      uname: memberName,
      avatar: _normalizeHttps(memberFace),
      content: reply.content.message,
      ctime: reply.ctime.toInt(),
      likeCount: reply.like.toInt(),
      isUpAuthor: upMid != null && upMid > 0 && mid == upMid,
      upLiked: reply.replyControl.upLike,
      location: reply.replyControl.location,
      timeDesc: reply.replyControl.timeDesc,
      emotes: emotes,
      pictures: pictures,
      mentions: mentions,
      jumps: jumps,
      shareLink: resolvedLink,
      sourceCover: _normalizeHttps(sourceCover),
      sourceTitle: sourceTitle,
      sourceUpName: sourceUpName,
      scanHint: scanHint,
    );
  }

  /// Adapts from PiliPlus's REST [ReplyItemModel].
  factory HarmonyReplyShareData.fromReplyModel(
    ReplyItemModel reply, {
    int? upMid,
    String sourceCover = '',
    String sourceTitle = '',
    String sourceUpName = '',
    String? shareLink,
    String scanHint = '扫码查看原评论',
  }) {
    final rpid = reply.rpid ?? 0;
    final oid = reply.oid ?? 0;
    final type = reply.type ?? 1;
    final mid = reply.mid ?? int.tryParse(reply.member?.mid ?? '') ?? 0;
    final rootId = reply.root ?? 0;

    final pictures = <String>[
      if (reply.content?.pictures != null)
        for (final pic in reply.content!.pictures!)
          if (pic.imgSrc != null && pic.imgSrc!.isNotEmpty)
            _normalizeHttps(pic.imgSrc!),
    ];

    final resolvedLink = (shareLink != null && shareLink.isNotEmpty)
        ? shareLink
        : buildBilibiliReplyLink(
            oid: oid,
            type: type,
            rpid: rpid,
            rootId: rootId,
          );

    return HarmonyReplyShareData(
      rpid: rpid,
      oid: oid,
      type: type,
      mid: mid,
      rootId: rootId,
      uname: reply.member?.uname ?? '',
      avatar: _normalizeHttps(reply.member?.avatar ?? ''),
      content: reply.content?.message ?? '',
      ctime: reply.ctime ?? 0,
      likeCount: reply.like ?? 0,
      isUpAuthor: upMid != null && upMid > 0 && mid == upMid,
      upLiked: reply.upAction?.like ?? false,
      location: reply.replyControl?.location ?? '',
      timeDesc: reply.replyControl?.timeDesc ?? '',
      pictures: pictures,
      shareLink: resolvedLink,
      sourceCover: _normalizeHttps(sourceCover),
      sourceTitle: sourceTitle,
      sourceUpName: sourceUpName,
      scanHint: scanHint,
    );
  }

  /// Flexible adapter accepting [HarmonyReplyShareData], gRPC [grpc_reply.ReplyInfo],
  /// or REST [ReplyItemModel]. Returns `null` for unsupported objects.
  static HarmonyReplyShareData? tryFromDynamic(
    Object? raw, {
    int? upMid,
    String sourceCover = '',
    String sourceTitle = '',
    String sourceUpName = '',
    String? shareLink,
    String scanHint = '扫码查看原评论',
  }) {
    if (raw is HarmonyReplyShareData) {
      return raw;
    }
    if (raw is grpc_reply.ReplyInfo) {
      return HarmonyReplyShareData.fromReplyInfo(
        raw,
        upMid: upMid,
        sourceCover: sourceCover,
        sourceTitle: sourceTitle,
        sourceUpName: sourceUpName,
        shareLink: shareLink,
        scanHint: scanHint,
      );
    }
    if (raw is ReplyItemModel) {
      return HarmonyReplyShareData.fromReplyModel(
        raw,
        upMid: upMid,
        sourceCover: sourceCover,
        sourceTitle: sourceTitle,
        sourceUpName: sourceUpName,
        shareLink: shareLink,
        scanHint: scanHint,
      );
    }
    return null;
  }

  final int rpid;
  final int oid;
  final int type;
  final int mid;
  final int rootId;
  final String uname;
  final String avatar;
  final String content;
  final int ctime;
  final int likeCount;
  final bool isUpAuthor;
  final bool upLiked;
  final String location;
  final String timeDesc;
  final List<HarmonyReplyEmote> emotes;
  final List<String> pictures;
  final List<HarmonyReplyMention> mentions;
  final List<HarmonyReplyJump> jumps;
  final String shareLink;
  final String sourceCover;
  final String sourceTitle;
  final String sourceUpName;
  final String scanHint;
  final int pageNumber;
  final int pageTotal;

  bool get hasSource => sourceTitle.isNotEmpty;

  /// Builds a canonical Bilibili reply permalink compatible with QR scanning.
  static String buildBilibiliReplyLink({
    required int oid,
    required int type,
    required int rpid,
    int rootId = 0,
  }) {
    final anchorRoot = rootId > 0 ? rootId : rpid;
    final secondary = rootId > 0 ? '&comment_secondary_id=$rpid' : '';
    if (type == 1 && oid > 0) {
      return 'https://www.bilibili.com/video/av$oid?comment_on=1&comment_root_id=$anchorRoot$secondary';
    }
    if ((type == 11 || type == 17) && oid > 0) {
      return 'https://t.bilibili.com/$oid?comment_on=1&comment_root_id=$anchorRoot$secondary';
    }
    if (type == 12 && oid > 0) {
      return 'https://www.bilibili.com/read/cv$oid?comment_on=1&comment_root_id=$anchorRoot$secondary';
    }
    if (oid > 0) {
      return 'https://www.bilibili.com/h5/comment/sub?oid=$oid&pageType=$type&root=$anchorRoot';
    }
    return 'https://www.bilibili.com';
  }

  static String _normalizeHttps(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('//')) return 'https:$trimmed';
    if (trimmed.startsWith('http://')) {
      return 'https://${trimmed.substring(7)}';
    }
    return trimmed;
  }
}

/// Rich-text reply parser ported from `biliharmony` `ReplyContentParser.ets`.
abstract final class HarmonyReplyContentParser {
  static final RegExp _htmlEntityRegex = RegExp(
    r'&(#(?:x[0-9A-Fa-f]+|\d+)|quot|apos|amp|lt|gt|nbsp);',
  );
  static final RegExp _webUrlRegex = RegExp(
    r'''(?:(?:(?:https?:|bilibili:|bililive:|abiliav:)?//)[^\s<>"'，。！？；、（）【】《》\[\]{}]+|(?:^|[^A-Za-z0-9._@-])((?:(?:(?:www|m|space|live(?:\.translucent)?|t|search|bangumi|player|h)\.)?bilibili\.com|(?:www\.)?(?:b23\.tv|bili(?:22|23|33|2233)\.cn))/[^\s<>"'，。！？；、（）【】《》\[\]{}]+))''',
    caseSensitive: false,
  );
  static final RegExp _urlTrailingPunctuationRegex = RegExp(
    r'[.,;!?，。！？；：、]+$',
  );
  static final RegExp _actionRegex = RegExp(
    r'(BV[0-9A-Za-z]{10}|(?:^|\s|[（(【\[])(?:\d{1,2}:)?[0-5]?\d:[0-5]\d|(?:^|[^A-Za-z])(?:av|cv|ep|ss|au|am)\d{1,18})',
    caseSensitive: false,
  );
  static final RegExp _leadingBracketRegex = RegExp(r'^[（(【\[]');
  static final RegExp _mentionColonRegex = RegExp(r'^\s*([:：])\s*');

  static String decodeHtmlEntities(String value) {
    return value.replaceAllMapped(_htmlEntityRegex, (Match match) {
      final token = match.group(1);
      if (token == null) return match.group(0) ?? '';
      if (token.startsWith('#x') || token.startsWith('#X')) {
        final code = int.tryParse(token.substring(2), radix: 16);
        return _safeFromCharCode(code) ?? match.group(0)!;
      }
      if (token.startsWith('#')) {
        final code = int.tryParse(token.substring(1), radix: 10);
        return _safeFromCharCode(code) ?? match.group(0)!;
      }
      switch (token) {
        case 'quot':
          return '"';
        case 'apos':
          return "'";
        case 'amp':
          return '&';
        case 'lt':
          return '<';
        case 'gt':
          return '>';
        case 'nbsp':
          return ' ';
        default:
          return match.group(0)!;
      }
    });
  }

  static String? _safeFromCharCode(int? codePoint) {
    if (codePoint == null ||
        codePoint < 0 ||
        codePoint > 0x10FFFF ||
        (codePoint >= 0xD800 && codePoint <= 0xDFFF)) {
      return null;
    }
    return String.fromCharCode(codePoint);
  }

  static String normalizeWhitespace(String value) {
    return value
        .replaceAll(RegExp(r'\r\n?|[\u0085\u2028\u2029]'), '\n')
        .replaceAll(
          RegExp(
            r'[\u00AD\u034F\u061C\u180E\u200B\u200E\u200F\u202A-\u202E\u2060-\u206F\uFEFF]',
          ),
          '',
        )
        .replaceAll(
          RegExp(r'[\u115F\u1160\u17B4\u17B5\u2800\u3164\uFFA0]'),
          ' ',
        )
        .replaceAll(
          RegExp(r'[ \t\f\v\u00A0\u1680\u2000-\u200A\u202F\u205F\u3000]+'),
          ' ',
        )
        .replaceAll(RegExp(r' *\n+ *'), '\n')
        .trim();
  }

  /// Splits reply content into text, emote, mention, URL, BV/av, and timestamp
  /// runs matching `biliharmony`'s `parseReplyContent`.
  static List<HarmonyReplyPart> parse(HarmonyReplyShareData data) {
    final parts = <HarmonyReplyPart>[];
    var rest = normalizeWhitespace(decodeHtmlEntities(data.content));

    while (rest.isNotEmpty) {
      var foundAt = rest.length;
      var foundLength = 0;
      HarmonyReplyEmote? foundEmote;
      HarmonyReplyJump? foundJump;
      HarmonyReplyMention? foundMention;
      var foundToken = '';

      for (final emote in data.emotes) {
        if (emote.text.isEmpty) continue;
        final at = rest.indexOf(emote.text);
        if (at >= 0 && at < foundAt) {
          foundAt = at;
          foundLength = emote.text.length;
          foundEmote = emote;
          foundJump = null;
          foundMention = null;
          foundToken = '';
        }
      }

      for (final jump in data.jumps) {
        if (jump.label.isEmpty) continue;
        final at = rest.indexOf(jump.label);
        if (at >= 0 && at < foundAt) {
          foundAt = at;
          foundLength = jump.label.length;
          foundEmote = null;
          foundJump = jump;
          foundMention = null;
          foundToken = '';
        }
      }

      for (final mention in data.mentions) {
        if (mention.label.isEmpty) continue;
        final at = rest.indexOf(mention.label);
        if (at >= 0 && at < foundAt) {
          foundAt = at;
          foundLength = mention.label.length;
          foundEmote = null;
          foundJump = null;
          foundMention = mention;
          foundToken = '';
        }
      }

      final webMatch = _webUrlRegex.firstMatch(rest);
      if (webMatch != null && webMatch.start < foundAt) {
        final rawUrl = webMatch.group(1) ?? webMatch.group(0) ?? '';
        final cleanUrl = rawUrl.replaceAll(_urlTrailingPunctuationRegex, '');
        if (cleanUrl.isNotEmpty) {
          foundAt =
              webMatch.start + (webMatch.group(0)!.length - rawUrl.length);
          foundLength = cleanUrl.length;
          foundEmote = null;
          foundJump = null;
          foundMention = null;
          foundToken = cleanUrl;
        }
      }

      final actionMatch = _actionRegex.firstMatch(rest);
      if (actionMatch != null) {
        final leading = actionMatch.group(0)!;
        final trimmed = leading.trim().replaceFirst(_leadingBracketRegex, '');
        final tokenAt = actionMatch.start + leading.indexOf(trimmed);
        if (trimmed.isNotEmpty && tokenAt < foundAt) {
          foundAt = tokenAt;
          foundLength = trimmed.length;
          foundEmote = null;
          foundJump = null;
          foundMention = null;
          foundToken = trimmed;
        }
      }

      if (foundLength <= 0 || foundAt >= rest.length) {
        parts.add(HarmonyReplyPart(text: rest));
        break;
      }

      if (foundAt > 0) {
        parts.add(HarmonyReplyPart(text: rest.substring(0, foundAt)));
      }

      if (foundEmote != null) {
        parts.add(
          HarmonyReplyPart(
            imageUrl: foundEmote.url,
            imageLabel: foundEmote.text,
            imageSize: foundEmote.size,
          ),
        );
      } else if (foundMention != null) {
        var label = foundMention.label;
        final tail = rest.substring(foundAt + foundLength);
        final colonMatch = _mentionColonRegex.firstMatch(tail);
        if (colonMatch != null) {
          label += colonMatch.group(1)!;
          foundLength += colonMatch.group(0)!.length;
        }
        parts.add(HarmonyReplyPart(text: label, linked: true));
      } else {
        parts.add(
          HarmonyReplyPart(
            text: foundJump != null ? foundJump.label : foundToken,
            linked: true,
          ),
        );
      }

      rest = rest.substring(foundAt + foundLength);
    }

    return parts;
  }
}
