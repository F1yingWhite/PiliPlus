import 'dart:convert';
import 'dart:math' as math;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/emote_tooltip_builder.dart';
import 'package:PiliPlus/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero.dart';
import 'package:PiliPlus/common/widgets/managed_rich_text.dart';
import 'package:PiliPlus/grpc/bilibili/im/interfaces/v1.pb.dart'
    show EmotionInfo;
import 'package:PiliPlus/grpc/bilibili/im/type.pb.dart' show Msg, MsgType;
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/pages/article/view.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class ChatItem extends StatelessWidget {
  static MsgType msgTypeFromValue(int value) {
    return MsgType.valueOf(value) ?? MsgType.EN_INVALID_MSG_TYPE;
  }

  const ChatItem({
    super.key,
    required this.item,
    required this.eInfos,
    this.emojiMap,
    this.textRegex,
    required this.onLongPress,
    required this.onSecondaryTapUp,
    required this.isOwner,
  });

  final Msg item;
  final List<EmotionInfo>? eInfos;
  final Map<String, ({String url, double size})>? emojiMap;
  final RegExp? textRegex;
  final VoidCallback onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;
  final bool isOwner;

  static const double _kOhosMaxImageDpr = 2.25;
  static const int _kMaxUnboundedImageHeight = 2048;

  static Color _cardSurface(ColorScheme colorScheme) =>
      colorScheme.surface == Colors.black
      ? colorScheme.surfaceContainerHigh
      : colorScheme.onInverseSurface;

  static final Expando<Object> _decodedContentCache = Expando<Object>(
    'chatItemDecodedContent',
  );

  // 消息来源
  // enum MsgSource {
  //     EN_MSG_SOURCE_AUTOREPLY_BY_FOLLOWED    = 8;  //
  //     EN_MSG_SOURCE_AUTOREPLY_BY_RECEIVE_MSG = 9;  //
  //     EN_MSG_SOURCE_AUTOREPLY_BY_KEYWORDS    = 10; //
  //     EN_MSG_SOURCE_AUTOREPLY_BY_VOYAGE      = 11; //
  // };
  @override
  Widget build(BuildContext context) {
    final msgType = item.msgType;
    // final isRevoke = msgType == MsgType.EN_MSG_TYPE_DRAW_BACK.value; // 撤回消息
    // if (isRevoke) {
    //   return const SizedBox.shrink();
    // }

    late final ThemeData theme = Theme.of(context);
    late final Color textColor = isOwner
        ? theme.colorScheme.onSecondaryContainer
        : theme.colorScheme.onSurface;
    late final dynamic content = () {
      final cached = _decodedContentCache[item];
      if (cached != null) return cached;
      try {
        final decoded = jsonDecode(item.content);
        if (decoded != null) {
          _decodedContentCache[item] = decoded;
        }
        return decoded;
      } catch (_) {
        return null;
      }
    }();

    Widget child = messageContent(
      context: context,
      theme: theme,
      content: content,
      textColor: textColor,
    );

    final isSystem =
        msgType == MsgType.EN_MSG_TYPE_VIDEO_CARD.value ||
        msgType == MsgType.EN_MSG_TYPE_TIP_MESSAGE.value ||
        msgType == MsgType.EN_MSG_TYPE_NOTIFY_MSG.value ||
        msgType == MsgType.EN_MSG_TYPE_PICTURE_CARD.value ||
        msgType == 16;

    if (!isSystem) {
      final isPic = msgType == MsgType.EN_MSG_TYPE_PIC.value; // 图片
      child = Row(
        mainAxisAlignment: isOwner ? .end : .start,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 300.0),
            decoration: BoxDecoration(
              color: isOwner
                  ? theme.colorScheme.secondaryContainer
                  : _cardSurface(theme.colorScheme),
              borderRadius: isOwner
                  ? const .only(
                      topLeft: .circular(16),
                      topRight: .circular(16),
                      bottomLeft: .circular(16),
                      bottomRight: .circular(6),
                    )
                  : const .only(
                      topLeft: .circular(16),
                      topRight: .circular(16),
                      bottomLeft: .circular(6),
                      bottomRight: .circular(16),
                    ),
            ),
            padding: isPic
                ? const .only(top: 8, bottom: 6, left: 8, right: 8)
                : const .only(top: 8, bottom: 6, left: 12, right: 12),
            child: Column(
              crossAxisAlignment: isOwner ? .end : .start,
              children: [
                child,
                isPic ? const SizedBox(height: 7) : const SizedBox(height: 2),
                if (item.msgStatus == 1)
                  Text(
                    '  已撤回',
                    style: theme.textTheme.labelSmall!.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                if (item.msgSource >= 8 && item.msgSource <= 11) ...[
                  Divider(
                    height: 10,
                    thickness: 1,
                    color: theme.colorScheme.outline.withValues(alpha: 0.2),
                  ),
                  Text(
                    '此条消息为自动回复',
                    style: theme.textTheme.labelMedium!.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 18),
          child: Text(
            DateFormatUtils.chatFormat(item.timestamp.toInt()),
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.outline),
          ),
        ),
        GestureDetector(
          behavior: .opaque,
          onLongPress: onLongPress,
          onSecondaryTapUp: onSecondaryTapUp,
          child: child,
        ),
      ],
    );
  }

  Widget messageContent({
    required BuildContext context,
    required ThemeData theme,
    required dynamic content,
    required Color textColor,
  }) {
    try {
      switch (msgTypeFromValue(item.msgType)) {
        case MsgType.EN_MSG_TYPE_NOTIFY_MSG:
          return msgTypeNotifyMsg_10(theme, content);
        case MsgType.EN_MSG_TYPE_PICTURE_CARD:
          return msgTypePictureCard_13(context, content);
        case MsgType.EN_MSG_TYPE_TIP_MESSAGE:
          return msgTypeTipMessage_18(theme, content);
        case MsgType.EN_MSG_TYPE_TEXT:
          return msgTypeText_1(theme, content: content, textColor: textColor);
        case MsgType.EN_MSG_TYPE_PIC || MsgType.EN_MSG_TYPE_CUSTOM_FACE:
          return msgTypePic_2(context, content);
        case MsgType.EN_MSG_TYPE_SHARE_V2:
          return msgTypeShareV2_7(content, textColor, theme);
        case MsgType.EN_MSG_TYPE_VIDEO_CARD:
          return msgTypeVideoCard_11(theme, content, textColor);
        case MsgType.EN_MSG_TYPE_ARTICLE_CARD:
          return msgTypeArticleCard_12(theme, content, textColor);
        case MsgType.EN_MSG_TYPE_COMMON_SHARE_CARD:
          return msgTypeCommonShareCard_14(theme, content, textColor);
        default:
          if (item.msgType == 16) {
            return msgType_16(theme, content, textColor);
          }
          return def(theme, textColor);
      }
    } catch (err) {
      return def(theme, textColor, err: err);
    }
  }

  Widget msgTypeCommonShareCard_14(
    ThemeData theme,
    dynamic content,
    Color textColor,
  ) {
    if (content['source'] == '直播') {
      return GestureDetector(
        behavior: .opaque,
        onTap: () {
          dynamic roomId = content['sourceID'];
          if (roomId is String) {
            roomId = int.tryParse(roomId);
          }
          if (roomId is int) {
            PageUtils.toLiveRoom(roomId);
          }
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NetworkImgLayer(
              width: 220,
              height: 123.75,
              src: content['cover'],
            ),
            const SizedBox(height: 6),
            Text(
              content['title'] ?? "",
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor,
                fontWeight: theme.bold,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '${content['author']} · 直播',
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    } else {
      return def(theme, textColor);
    }
  }

  Widget msgTypeArticleCard_12(
    ThemeData theme,
    dynamic content,
    Color textColor,
  ) {
    return GestureDetector(
      behavior: .opaque,
      onTap: () => ArticlePage.toArticlePage(
        id: content['rid'].toString(),
        type: .read,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (content['image_urls'] case final List urls
              when urls.isNotEmpty) ...[
            Row(
              spacing: 4,
              children: [
                for (final url in urls.take(3))
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: Style.aspectRatio16x9,
                      child: NetworkImgLayer.adaptive(
                        src: url is String ? url : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (content['title'] case final String title when title.isNotEmpty)
            Text(
              title,
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor,
                fontWeight: theme.bold,
              ),
            ),
          if (content['summary'] case final String summary
              when summary.isNotEmpty) ...[
            const SizedBox(height: 1),
            Text(
              summary,
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor.withValues(alpha: 0.6),
                fontSize: 12,
                overflow: TextOverflow.ellipsis,
              ),
              maxLines: 2,
            ),
          ],
        ],
      ),
    );
  }

  Widget msgType_16(ThemeData theme, content, Color textColor) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400),
        decoration: BoxDecoration(
          color: _cardSurface(theme.colorScheme),
          borderRadius: const BorderRadius.all(Radius.circular(16)),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(
              content['main_title'],
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor,
                fontWeight: theme.bold,
              ),
            ),
            for (final i in content['sub_cards'])
              GestureDetector(
                onTap: () async {
                  final jumpUrl = i['jump_url'];
                  if (jumpUrl is! String || jumpUrl.isEmpty) return;
                  String? bvid = IdUtils.bvRegex
                      .firstMatch(jumpUrl)
                      ?.group(0);
                  if (bvid != null) {
                    SmartDialog.showLoading();
                    try {
                      final res = await SearchHttp.ab2cWithDimension(
                        bvid: bvid,
                      );
                      final cid = res?.cid;
                      if (cid != null) {
                        PageUtils.toVideoPage(
                          bvid: bvid,
                          cid: cid,
                          cover: i['cover_url'],
                          dimension: res!.dimension,
                          // title: res.title,
                        );
                      }
                    } catch (err) {
                      SmartDialog.showToast(err.toString());
                    } finally {
                      SmartDialog.dismiss(status: SmartStatus.loading);
                    }
                  } else {
                    SmartDialog.showToast('未匹配到 BV 号');
                    PageUtils.handleWebview(jumpUrl);
                  }
                },
                child: Row(
                  spacing: 6,
                  children: [
                    NetworkImgLayer(
                      width: 130,
                      height: 73.125,
                      src: i['cover_url'],
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i['field1'],
                            maxLines: 2,
                            style: TextStyle(
                              letterSpacing: 0.6,
                              height: 1.5,
                              color: textColor,
                              fontWeight: theme.bold,
                            ),
                          ),
                          Text(
                            i['field2'],
                            style: TextStyle(
                              letterSpacing: 0.6,
                              height: 1.5,
                              color: textColor.withValues(alpha: 0.6),
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            i['field3'],
                            style: TextStyle(
                              letterSpacing: 0.6,
                              height: 1.5,
                              color: textColor.withValues(alpha: 0.6),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget msgTypeVideoCard_11(
    ThemeData theme,
    content,
    Color textColor,
  ) {
    String? attachMsg;
    try {
      attachMsg = content['attach_msg']?['content'];
    } catch (_) {}

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400.0),
        decoration: BoxDecoration(
          borderRadius: Style.mdRadius,
          color: _cardSurface(theme.colorScheme),
        ),
        child: GestureDetector(
          behavior: .opaque,
          onTap: () async {
            final bvid = content["bvid"];
            if (bvid is! String || bvid.isEmpty) return;
            SmartDialog.showLoading();
            try {
              final res = await SearchHttp.ab2cWithDimension(
                bvid: bvid,
              );
              final cid = res?.cid;
              if (cid != null) {
                PageUtils.toVideoPage(
                  bvid: bvid,
                  cid: cid,
                  cover: content['cover'],
                  dimension: res!.dimension,
                  // title: res.title,
                );
              }
            } catch (err) {
              SmartDialog.showToast(err.toString());
            } finally {
              SmartDialog.dismiss(status: SmartStatus.loading);
            }
          },
          child: Column(
            crossAxisAlignment: .stretch,
            children: [
              Stack(
                clipBehavior: .none,
                children: [
                  AspectRatio(
                    aspectRatio: Style.aspectRatio16x9,
                    child: NetworkImgLayer.adaptive(
                      src: content['cover'],
                      borderRadius: const .vertical(top: Style.imgRadius),
                    ),
                  ),
                  PBadge(
                    left: 6,
                    bottom: 6,
                    type: .gray,
                    text: content['times'] == 0
                        ? '--:--'
                        : DurationUtils.formatDuration(content['times']),
                  ),
                ],
              ),
              Padding(
                padding: const .symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  content['times'] == 0 ? '内容已失效' : content['title'],
                  style: TextStyle(
                    letterSpacing: 0.6,
                    height: 1.5,
                    color: textColor,
                    fontWeight: theme.bold,
                  ),
                ),
              ),
              if (attachMsg?.isNotEmpty ?? false)
                Container(
                  margin: const .fromLTRB(12, 0, 12, 8),
                  padding: const .symmetric(horizontal: 11, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: const .all(.circular(6)),
                  ),
                  child: msgTypeText_1(
                    theme,
                    content: content['attach_msg'],
                    textColor: textColor,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget msgTypeShareV2_7(dynamic content, Color textColor, ThemeData theme) {
    String? type;
    GestureTapCallback onTap;
    switch (content['source']) {
      // album
      case 2:
        type = '相簿';
        onTap = () => PageUtils.pushDynFromId(rid: content['id']);
        break;

      // video
      case 5:
        type = '视频';
        onTap = () async {
          dynamic aid = content['id'];
          if (aid is String) {
            aid = int.tryParse(aid);
          }
          dynamic bvid = content["bvid"];
          if (aid == null && bvid == null) {
            SmartDialog.showToast('null');
            return;
          }
          bvid ??= IdUtils.av2bv(aid);
          SmartDialog.showLoading();
          try {
            final res = await SearchHttp.ab2cWithDimension(
              bvid: bvid,
            );
            final cid = res?.cid;
            if (cid != null) {
              PageUtils.toVideoPage(
                aid: aid,
                bvid: bvid,
                cid: cid,
                cover: content['thumb'],
                dimension: res!.dimension,
                // title: res.title,
              );
            }
          } catch (err) {
            SmartDialog.showToast(err.toString());
          } finally {
            SmartDialog.dismiss(status: SmartStatus.loading);
          }
        };
        break;

      // article
      case 6:
        type = '专栏';
        onTap = () => ArticlePage.toArticlePage(
          id: content['id'].toString(),
          type: .read,
        );
        break;

      // dynamic
      case 11:
        type = '动态';
        onTap = () => PageUtils.pushDynFromId(id: content['id']);
        break;

      // pgc
      case 16:
        onTap = () {
          final epId = safeToInt(content['id']);
          if (epId != null) {
            PageUtils.viewPgc(epId: epId);
          }
        };
        break;

      default:
        onTap = () => SmartDialog.showToast(
          'unsupported source type: ${content['source']}',
        );
    }
    return GestureDetector(
      onTap: onTap,
      behavior: .opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NetworkImgLayer(
            width: 220,
            height: 123.75,
            src: content['thumb'],
          ),
          const SizedBox(height: 6),
          Text(
            content['title'] ?? "",
            style: TextStyle(
              letterSpacing: 0.6,
              height: 1.5,
              color: textColor,
              fontWeight: theme.bold,
            ),
          ),
          if (content['source'] == 6 &&
              (content['headline'] as String?)?.isNotEmpty == true) ...[
            const SizedBox(height: 1),
            Text(
              content['headline'],
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor,
                fontWeight: theme.bold,
              ),
            ),
          ],
          if (content['author'] != null) ...[
            const SizedBox(height: 1),
            Text(
              '${content['author']}${type != null ? ' · $type' : ''}',
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget msgTypePic_2(BuildContext context, Map content) {
    final url = content['url'];
    final heroTag = '${item.msgKey}';
    final imgWidth = (content['width'] as num?)?.toDouble() ?? 0;
    final imgHeight = (content['height'] as num?)?.toDouble() ?? 0;
    final bool validSize = imgWidth > 0 && imgHeight > 0;
    final width = validSize ? math.min(220.0, imgWidth) : 220.0;
    final ratio = validSize ? imgHeight / imgWidth : 1.0;
    final displayRatio = math.min(ratio, Style.imgMaxRatio);
    final displayHeight = width * displayRatio;
    final alignment = ratio > Style.imgMaxRatio
        ? Alignment.topCenter
        : Alignment.center;
    Widget child;
    if (url is String &&
        url.isNotEmpty &&
        (!validSize || ratio > Style.imgMaxRatio)) {
      final rawDpr = MediaQuery.devicePixelRatioOf(context);
      final effectiveDpr = PlatformUtils.isOhos
          ? rawDpr.clamp(1.0, _kOhosMaxImageDpr)
          : rawDpr;
      final maxW = (width * effectiveDpr).ceil().clamp(64, 2048);
      child = ClipRRect(
        borderRadius: Style.mdRadius,
        child: Image(
          image: ResizeImage(
            CachedNetworkImageProvider(
              ImageUtils.thumbnailUrl(url, quality: 10),
            ),
            width: maxW,
            height: _kMaxUnboundedImageHeight,
            policy: ResizeImagePolicy.fit,
          ),
          width: width,
          height: displayHeight,
          fit: BoxFit.cover,
          alignment: alignment,
          gaplessPlayback: true,
          filterQuality: .low,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      );
    } else {
      child = NetworkImgLayer(
        width: width,
        height: displayHeight,
        src: url is String ? url : null,
        alignment: alignment,
      );
    }
    if (ratio <= Style.imgMaxRatio) {
      child = fromHero(
        tag: '$url$heroTag',
        child: child,
      );
    }
    return GestureDetector(
      onTap: () {
        if (url is String && url.isNotEmpty) {
          PageUtils.imageView(
            imgList: [
              SourceModel(
                url: url,
                width: validSize ? imgWidth.round() : null,
                height: validSize ? imgHeight.round() : null,
                isLongPic: ratio > Style.imgMaxRatio,
              ),
            ],
            tag: heroTag,
          );
        }
      },
      child: child,
    );
  }

  Widget msgTypeTipMessage_18(ThemeData theme, content) {
    final raw = content is Map ? content['content'] : null;
    String text = '';
    if (raw is String) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          text = decoded
              .map((e) => e is Map && e['text'] != null ? '${e['text']}' : '')
              .join('\n');
        } else {
          text = raw;
        }
      } catch (_) {
        text = raw;
      }
    } else if (raw is List) {
      text = raw
          .map((e) => e is Map && e['text'] != null ? '${e['text']}' : '')
          .join('\n');
    } else if (raw != null) {
      text = '$raw';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          height: 1.5,
          letterSpacing: 0.6,
          color: theme.colorScheme.outline.withValues(alpha: 0.8),
        ),
      ),
    );
  }

  static final Map<String, RegExp> _emoteRegexCache = <String, RegExp>{};

  static RegExp _resolveEmoteRegex(Iterable<String> keys) {
    final patternStr =
        '${Constants.urlRegex.pattern}|${keys.map(RegExp.escape).join('|')}';
    final cached = _emoteRegexCache.remove(patternStr);
    if (cached != null) {
      _emoteRegexCache[patternStr] = cached;
      return cached;
    }
    final compiled = RegExp(patternStr);
    if (_emoteRegexCache.length >= 64) {
      _emoteRegexCache.remove(_emoteRegexCache.keys.first);
    }
    _emoteRegexCache[patternStr] = compiled;
    return compiled;
  }

  Widget msgTypeText_1(
    ThemeData theme, {
    required dynamic content,
    required Color textColor,
  }) {
    final style = TextStyle(color: textColor, letterSpacing: 0.6, height: 1.5);
    final List<InlineSpan> children = [];
    final Map<String, ({String url, double size})> resolvedEmojiMap;
    final RegExp regex;
    if (textRegex != null && emojiMap != null) {
      resolvedEmojiMap = emojiMap!;
      regex = textRegex!;
    } else if (eInfos != null && eInfos!.isNotEmpty) {
      resolvedEmojiMap = {
        for (final e in eInfos!)
          if (e.text.isNotEmpty)
            e.text: (
              url: e.hasGifUrl() ? e.gifUrl : e.url,
              size: e.size * 22.0,
            ),
      };
      regex = resolvedEmojiMap.isNotEmpty
          ? _resolveEmoteRegex(resolvedEmojiMap.keys)
          : Constants.urlRegex;
    } else {
      resolvedEmojiMap = const {};
      regex = Constants.urlRegex;
    }
    content['content'].splitMapJoin(
      regex,
      onMatch: (Match match) {
        final matchStr = match[0]!;
        if (matchStr.startsWith('[')) {
          final emoji = resolvedEmojiMap[matchStr];
          if (emoji != null) {
            final size = emoji.size;
            final url = emoji.url;
            children.add(
              WidgetSpan(
                rawText: matchStr,
                child: emoteTooltipBuilder(
                  url: url,
                  emote: matchStr,
                  triggerMode: .tap,
                  colorScheme: theme.colorScheme,
                  child: NetworkImgLayer(
                    width: size,
                    height: size,
                    src: url,
                    type: .emote,
                  ),
                ),
              ),
            );
          } else {
            children.add(TextSpan(text: matchStr, style: style));
          }
        } else {
          children.add(
            TextSpan(
              text: matchStr,
              style: style.copyWith(color: theme.colorScheme.primary),
              recognizer: NoDeadlineTapGestureRecognizer()
                ..onTap = () => PiliScheme.routePushFromUrl(matchStr),
            ),
          );
        }
        return '';
      },
      onNonMatch: (String text) {
        children.add(TextSpan(text: text, style: style));
        return '';
      },
    );
    return ManagedRichText.selection(TextSpan(children: children));
  }

  Widget msgTypeNotifyMsg_10(ThemeData theme, content) {
    List? modules = content['modules'] as List?;
    List<Widget>? jumpItem([String index = '']) {
      final String? uri = content['jump_uri$index'];
      if (uri != null && uri.isNotEmpty) {
        final String? text = content['jump_text$index'];
        return [
          Divider(color: theme.colorScheme.primary.withValues(alpha: 0.05)),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => PiliScheme.routePushFromUrl(uri),
            child: Text(
              text != null && text.isNotEmpty ? text : '查看详情',
            ),
          ),
        ];
      }
      return null;
    }

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400),
        decoration: BoxDecoration(
          color: _cardSurface(theme.colorScheme),
          borderRadius: const BorderRadius.all(Radius.circular(16)),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              content['title'],
              style: theme.textTheme.titleMedium!.copyWith(
                fontWeight: theme.bold,
              ),
            ),
            Divider(color: theme.colorScheme.primary.withValues(alpha: 0.05)),
            if ((content['text'] as String?)?.isNotEmpty == true)
              Text(content['text']),
            if (modules != null && modules.isNotEmpty) ...[
              const SizedBox(height: 4),
              ...modules.map(
                (e) => Row(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 80,
                      child: Text(
                        e['title'],
                        style: TextStyle(color: theme.colorScheme.outline),
                      ),
                    ),
                    Expanded(child: Text(e['detail'])),
                  ],
                ),
              ),
            ],
            ...?jumpItem(),
            ...?jumpItem('_2'),
            ...?jumpItem('_3'),
          ],
        ),
      ),
    );
  }

  Widget msgTypePictureCard_13(BuildContext context, dynamic content) {
    final picUrl = content['pic_url'];
    if (picUrl is! String || picUrl.isEmpty) {
      return const SizedBox.shrink();
    }
    final String? url = content['jump_url'];
    final rawDpr = MediaQuery.devicePixelRatioOf(context);
    final effectiveDpr = PlatformUtils.isOhos
        ? rawDpr.clamp(1.0, _kOhosMaxImageDpr)
        : rawDpr;
    final maxW = (400.0 * effectiveDpr).ceil().clamp(64, 2048);
    final Widget image = Image(
      image: ResizeImage(
        CachedNetworkImageProvider(
          ImageUtils.thumbnailUrl(picUrl),
        ),
        width: maxW,
        height: _kMaxUnboundedImageHeight,
        policy: ResizeImagePolicy.fit,
      ),
      gaplessPlayback: true,
      filterQuality: .low,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    Widget child = ClipRRect(
      borderRadius: Style.mdRadius,
      child: image,
    );
    if (url != null && url.isNotEmpty) {
      child = GestureDetector(
        onTap: () => PiliScheme.routePushFromUrl(url),
        child: child,
      );
    }
    return SizedBox(width: 400.0, child: child);
  }

  Widget def(ThemeData theme, Color textColor, {err}) {
    return Text(
      '${item.content}${err != null ? '\n\ntype: ${msgTypeFromValue(item.msgType)}\nerr: $err' : ''}',
      style: TextStyle(
        letterSpacing: 0.6,
        height: 1.5,
        color: textColor,
        fontWeight: theme.bold,
      ),
    );
  }
}
