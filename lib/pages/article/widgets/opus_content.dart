import 'dart:collection';
import 'dart:math' as math;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/button/style.dart';
import 'package:PiliPlus/common/widgets/emote_tooltip_builder.dart';
import 'package:PiliPlus/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/image/cached_network_svg_image.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/image/opus_image_layout.dart';
import 'package:PiliPlus/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero.dart';
import 'package:PiliPlus/common/widgets/managed_rich_text.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_reverse.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/models/dynamics/article_content_model.dart'
    show ArticleContentModel, Rich, Style, Word, Node;
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/article/widgets/dyn_blocked_layout.dart';
import 'package:PiliPlus/pages/dynamics/widgets/vote.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_highlight/languages/all.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/github-dark.dart';
import 'package:re_highlight/styles/github.dart';

class OpusContent extends StatelessWidget {
  final List<ArticleContentModel> opus;
  final ValueGetter<List<SourceModel>> images;
  final String opusId;
  final bool reverse;

  const OpusContent({
    super.key,
    required this.opus,
    required this.images,
    required this.opusId,
    required this.reverse,
  });

  static InlineSpan _node2Widget({
    required Node item,
    bool isQuote = false,
    required String opusId,
    required ThemeData theme,
    required ValueGetter<double> surfaceLuminance,
  }) {
    const iconSize = 17.0;
    switch (item.type) {
      case 'TEXT_NODE_TYPE_RICH' when (item.rich != null):
        final rich = item.rich!;
        switch (rich.type) {
          case 'RICH_TEXT_NODE_TYPE_EMOJI':
            if (rich.emoji case final emoji?) {
              final size = 20.0 * emoji.size;
              return WidgetSpan(
                rawText: rich.origText,
                child: emoteTooltipBuilder(
                  url: emoji.url,
                  triggerMode: .tap,
                  emote: rich.origText,
                  jumpUrl: emoji.jumpUrl,
                  colorScheme: theme.colorScheme,
                  child: NetworkImgLayer(
                    width: size,
                    height: size,
                    src: emoji.url,
                    type: .emote,
                  ),
                ),
              );
            }
            return const TextSpan();
          default:
            InlineSpan? icon;
            final isRich = rich.type != 'RICH_TEXT_NODE_TYPE_TEXT';
            final color = isRich ? theme.colorScheme.primary : null;
            switch (rich.type) {
              case 'RICH_TEXT_NODE_TYPE_WEB':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.link,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_AV':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_OPUS':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.article_outlined,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_VOTE':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.bar_chart_rounded,
                    size: iconSize,
                    color: theme.colorScheme.primary,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_LOTTERY':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.redeem_rounded,
                    size: iconSize,
                    color: theme.colorScheme.primary,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_LIVE':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.live_tv,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_COMMENT':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    FontAwesomeIcons.comment,
                    color: color,
                    size: 16,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_GAME':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.sports_esports_outlined,
                    color: color,
                    size: 19,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_MUSIC':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    MdiIcons.musicCircleOutline,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_GOODS':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.shopping_bag_outlined,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_MANGA':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.newspaper,
                    color: color,
                    size: iconSize,
                  ),
                );
            }
            return TextSpan(
              style: _getStyle(rich.style, color: color, theme: theme),
              children: [
                ?icon,
                if (isRich)
                  const TextSpan(text: ' ', style: TextStyle(height: 1)),
                TextSpan(
                  text: '${rich.text}',
                  recognizer: NoDeadlineTapGestureRecognizer()
                    ..onTap = () {
                      switch (rich.type) {
                        case 'RICH_TEXT_NODE_TYPE_AT':
                          Get.toNamed('/member?mid=${rich.rid}');
                        case 'RICH_TEXT_NODE_TYPE_VOTE':
                          final rid = parseIntOrNull(rich.rid);
                          final ctx = Get.context;
                          if (rid != null && ctx != null) {
                            showVoteDialog(ctx, rid);
                          }
                        case 'RICH_TEXT_NODE_TYPE_LOTTERY':
                          Get.toNamed(
                            '/webview',
                            parameters: {
                              'url':
                                  'https://www.bilibili.com/h5/lottery/result?business_id=$opusId',
                            },
                          );
                        default:
                          if (rich.jumpUrl != null) {
                            PiliScheme.routePushFromUrl(rich.jumpUrl!);
                          }
                      }
                    },
                ),
              ],
            );
        }
      case 'TEXT_NODE_TYPE_FORMULA':
        if (item.formula?.latexContent case final latex?
            when latex.isNotEmpty) {
          return WidgetSpan(
            child: CachedNetworkSVGImage(
              cacheKey: latex,
              semanticsLabel: latex,
              '${HttpString.apiBaseUrl}/x/web-frontend/mathjax/tex?formula=${Uri.encodeComponent(latex)}',
              colorFilter: ColorFilter.mode(
                theme.colorScheme.onSurfaceVariant,
                BlendMode.srcIn,
              ),
              alignment: .centerLeft,
              placeholderBuilder: (_) => Text(latex),
              errorBuilder: (_) => Text(latex),
            ),
          );
        }
        return const TextSpan();
      default:
        if (item.link case final link?) {
          final linkUrl = link.link;
          return TextSpan(
            text: link.showText,
            style: _getStyle(
              link.style,
              color: theme.colorScheme.primary,
              fontSize: link.effectiveFontSize,
              theme: theme,
            ),
            recognizer: linkUrl != null && linkUrl.isNotEmpty
                ? (NoDeadlineTapGestureRecognizer()
                    ..onTap = () => PiliScheme.routePushFromUrl(linkUrl))
                : null,
          );
        }
        return _getSpan(
          item.word,
          brightness: theme.colorScheme.brightness,
          surfaceLuminance: surfaceLuminance,
          defaultColor: isQuote ? theme.colorScheme.onSurfaceVariant : null,
          theme: theme,
        );
    }
  }

  static TextStyle _getStyle(
    Style? style, {
    Color? color,
    double? fontSize,
    required ThemeData theme,
  }) => TextStyle(
    decoration: style?.strikethrough == true
        ? TextDecoration.lineThrough
        : null,
    decorationColor: color,
    fontStyle: style?.italic == true ? .italic : null,
    fontWeight: style?.bold == true ? theme.bold : null,
    color: color,
    fontSize: style?.fontSize ?? fontSize ?? 16,
  );

  static TextSpan _getSpan(
    Word? word, {
    Color? defaultColor,
    required Brightness brightness,
    required ValueGetter<double> surfaceLuminance,
    required ThemeData theme,
  }) {
    Color? color;
    if (word?.adaptiveColor(brightness) case final c?) {
      final tmpColor = Color(c);
      double max = tmpColor.computeLuminance();
      double min = surfaceLuminance();
      if (max < min) {
        final tmp = max;
        max = min;
        min = tmp;
      }

      // WCAG AA : (max + 0.05) / (min + 0.05) > 3.0
      if (max > 3.0 * min + 0.1) {
        color = tmpColor;
      }
    }
    return TextSpan(
      text: word?.words,
      style: _getStyle(
        word?.style,
        color: color ?? defaultColor,
        fontSize: word?.effectiveFontSize,
        theme: theme,
      ),
    );
  }

  static final Highlight _sharedHighlight = Highlight()
    ..registerLanguages(builtinAllLanguages);

  static const int _maxHighlightCacheSize = 64;
  static final LinkedHashMap<(String, String, bool), InlineSpan>
  _highlightCache = LinkedHashMap();

  static InlineSpan _getHighlightedCodeSpan(
    String content,
    String lang,
    String normalizedLang,
    bool isDarkMode,
  ) {
    final key = (content, lang, isDarkMode);
    final cached = _highlightCache.remove(key);
    if (cached != null) {
      _highlightCache[key] = cached;
      return cached;
    }
    final renderer = TextSpanRenderer(
      null,
      isDarkMode ? githubDarkTheme : githubTheme,
    );
    _sharedHighlight
        .highlightAuto(
          content,
          lang == 'language-clike' ? const ['c', 'java'] : [normalizedLang],
        )
        .render(renderer);
    final span = renderer.span ?? TextSpan(text: content);
    if (_highlightCache.length >= _maxHighlightCacheSize) {
      _highlightCache.remove(_highlightCache.keys.first);
    }
    _highlightCache[key] = span;
    return span;
  }

  static const int _kMaxLongPicPixels = 1048576; // Hard 4.0 MB RGBA ceiling
  static const int _kMaxUnboundedImageHeight = 2048;
  static const double _kOhosMaxImageDpr = 2.25;

  @override
  Widget build(BuildContext context) {
    // if (kDebugMode) debugPrint('opusContent');
    if (opus.isEmpty) {
      return const SliverToBoxAdapter();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cardColor = colorScheme.surface == Colors.black
        ? colorScheme.surfaceContainerHigh
        : colorScheme.onInverseSurface;
    late final isDarkMode = colorScheme.isDark;
    final cardHeight = math.max(
      65.0,
      MediaQuery.textScalerOf(context).scale(65.0),
    );
    final rawDpr = MediaQuery.devicePixelRatioOf(context);
    final effectiveDpr = PlatformUtils.isOhos
        ? rawDpr.clamp(1.0, _kOhosMaxImageDpr)
        : rawDpr;
    final capOhosDpr = effectiveDpr != rawDpr;
    final cappedMediaQuery = capOhosDpr
        ? MediaQuery.of(context).copyWith(devicePixelRatio: _kOhosMaxImageDpr)
        : null;
    double? surfaceLuminance;
    double getSurfaceLuminance() =>
        surfaceLuminance ??= colorScheme.surface.computeLuminance();
    final firstHeroIndexByUrl = <String, int>{};
    for (var i = 0; i < opus.length; i++) {
      final element = opus[i];
      if (element.paraType == 2 && element.pic != null) {
        final pics = element.pic!.pics;
        if (pics != null && pics.length == 1) {
          final pic = pics.first;
          final url = pic.url;
          if (url != null && !(pic.isLongPic ?? false)) {
            firstHeroIndexByUrl.putIfAbsent(url, () => i);
          }
        }
      }
    }

    return SliverListReverse.separated(
      reverse: reverse,
      itemCount: opus.length,
      itemBuilder: (context, index) {
        final element = opus[index];
        try {
          switch (element.paraType) {
            case 1 || 4:
              final isQuote = element.paraType == 4;
              List<InlineSpan>? spans;
              if (element.text?.nodes case final nodes?) {
                spans = nodes
                    .map(
                      (item) => _node2Widget(
                        item: item,
                        isQuote: isQuote,
                        opusId: opusId,
                        theme: theme,
                        surfaceLuminance: getSurfaceLuminance,
                      ),
                    )
                    .toList();
              } else if (element.blockquote?.children case final children?) {
                spans = [
                  for (final child in children)
                    ...?child.text?.nodes?.map(
                      (item) => _node2Widget(
                        item: item,
                        isQuote: isQuote,
                        opusId: opusId,
                        theme: theme,
                        surfaceLuminance: getSurfaceLuminance,
                      ),
                    ),
                ];
              }
              Widget widget = ManagedRichText(
                TextSpan(children: spans),
                textAlign: switch (element.align) {
                  1 => .center,
                  2 => .end,
                  _ => null,
                },
              );
              if (isQuote) {
                widget = Container(
                  padding: const .only(left: 8, top: 4, right: 4, bottom: 4),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: colorScheme.outlineVariant,
                        width: 4,
                      ),
                    ),
                    borderRadius: const .all(Radius.circular(6)),
                    color: cardColor,
                  ),
                  child: widget,
                );
              }
              return widget;
            case 2 when (element.pic != null):
              final pics = element.pic!.pics!;
              if (pics.length == 1) {
                final pic = pics.first;
                final isLongPic = pic.isLongPic ?? false;
                final picW = pic.width;
                final picH = pic.height;
                final hasValidDimensions =
                    picW != null && picW > 0 && picH != null && picH > 0;
                Widget child;
                if (isLongPic && hasValidDimensions) {
                  final displayW = math.min(
                    MediaQuery.sizeOf(context).width,
                    picW,
                  );
                  final reqW = math
                      .min((displayW * effectiveDpr).ceil(), picW.ceil())
                      .clamp(64, 720);
                  final minW = math.min(120, reqW);
                  final cappedW = math.min(
                    reqW,
                    math
                        .sqrt(_kMaxLongPicPixels * picW / picH)
                        .floor()
                        .clamp(minW, reqW),
                  );
                  child = Image(
                    image: ResizeImage(
                      CachedNetworkImageProvider(
                        ImageUtils.thumbnailUrl(pic.url!, quality: 60),
                      ),
                      width: cappedW,
                    ),
                    fit: .cover,
                    gaplessPlayback: true,
                    filterQuality: .low,
                    frameBuilder: (_, imageChild, frame, wasSynchronouslyLoaded) {
                      if (wasSynchronouslyLoaded || frame != null) {
                        return imageChild;
                      }
                      return Image.asset(
                        Assets.loading,
                        gaplessPlayback: true,
                        cacheWidth: 160,
                      );
                    },
                    errorBuilder: (_, _, _) => Image.asset(
                      Assets.loading,
                      gaplessPlayback: true,
                      cacheWidth: 160,
                    ),
                  );
                } else if (!hasValidDimensions) {
                  final maxW = (MediaQuery.sizeOf(context).width * effectiveDpr)
                      .ceil()
                      .clamp(64, 2048);
                  child = Image(
                    image: ResizeImage(
                      CachedNetworkImageProvider(
                        ImageUtils.thumbnailUrl(pic.url!, quality: 60),
                      ),
                      width: maxW,
                      height: _kMaxUnboundedImageHeight,
                      policy: ResizeImagePolicy.fit,
                    ),
                    gaplessPlayback: true,
                    filterQuality: .low,
                    frameBuilder: (_, imageChild, frame, wasSynchronouslyLoaded) {
                      if (wasSynchronouslyLoaded || frame != null) {
                        return imageChild;
                      }
                      return Image.asset(
                        Assets.loading,
                        gaplessPlayback: true,
                        cacheWidth: 160,
                      );
                    },
                    errorBuilder: (_, _, _) => Image.asset(
                      Assets.loading,
                      gaplessPlayback: true,
                      cacheWidth: 160,
                    ),
                  );
                } else {
                  child = CachedNetworkImage(
                    gaplessPlayback: true,
                    imageUrl: ImageUtils.thumbnailUrl(pic.url!, quality: 60),
                    fadeInDuration: const Duration(milliseconds: 120),
                    fadeOutDuration: const Duration(milliseconds: 120),
                    placeholder: (_, _) => Image.asset(
                      Assets.loading,
                      gaplessPlayback: true,
                      cacheWidth: 160,
                    ),
                  );
                }
                if (cappedMediaQuery != null) {
                  child = MediaQuery(
                    data: cappedMediaQuery,
                    child: child,
                  );
                }
                if (!isLongPic && firstHeroIndexByUrl[pic.url!] == index) {
                  child = fromHero(
                    tag: '${pic.url!}$hashCode',
                    child: child,
                  );
                }
                if (pic.width != null && pic.height != null) {
                  child = OpusImageLayout(
                    width: pic.width!,
                    height: pic.height!,
                    child: child,
                  );
                }
                final images = this.images();
                child = GestureDetector(
                  behavior: .translucent,
                  onTap: () => PageUtils.imageView(
                    imgList: images,
                    initialPage: math.max(
                      0,
                      images.indexWhere((e) => e.url == pic.url),
                    ),
                    quality: 60,
                    tag: hashCode.toString(),
                  ),
                  child: child,
                );
                if (pic.comment != null) {
                  child = Column(
                    spacing: 6,
                    mainAxisSize: .min,
                    crossAxisAlignment: .stretch,
                    children: [
                      child,
                      Text(
                        pic.comment!,
                        textAlign: .center,
                        style: TextStyle(color: colorScheme.outline),
                      ),
                    ],
                  );
                }
                return child;
              } else {
                return ImageGridView(
                  picArr: pics
                      .map(
                        (e) => ImageModel(
                          width: e.width,
                          height: e.height,
                          url: e.url!,
                        ),
                      )
                      .toList(),
                );
              }
            case 3:
              if (element.line?.pic case final pic?) {
                final height = pic.height?.toDouble();
                if (height == null) {
                  final maxW = (MediaQuery.sizeOf(context).width * effectiveDpr)
                      .ceil()
                      .clamp(64, 2048);
                  return Image(
                    image: ResizeImage(
                      CachedNetworkImageProvider(
                        ImageUtils.thumbnailUrl(pic.url!),
                      ),
                      width: maxW,
                      height: _kMaxUnboundedImageHeight,
                      policy: ResizeImagePolicy.fit,
                    ),
                    fit: .contain,
                    gaplessPlayback: true,
                    filterQuality: .low,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  );
                }
                Widget lineImg = CachedNetworkImage(
                  fit: .contain,
                  height: height,
                  isCacheWidth: false,
                  gaplessPlayback: true,
                  imageUrl: ImageUtils.thumbnailUrl(pic.url!),
                );
                if (cappedMediaQuery != null) {
                  lineImg = MediaQuery(
                    data: cappedMediaQuery,
                    child: lineImg,
                  );
                }
                return lineImg;
              } else {
                return const Divider();
              }
            case 5 when (element.list?.children?.isNotEmpty == true):
              return ManagedRichText(
                TextSpan(
                  children: element.list!.children!.mapIndexed((i, e) {
                    return TextSpan(
                      children: [
                        const WidgetSpan(
                          child: Icon(MdiIcons.circleMedium),
                          alignment: .middle,
                        ),
                        ...?e.children?.map((child) {
                          return TextSpan(
                            children: child.text?.nodes
                                ?.map(
                                  (item) => _node2Widget(
                                    item: item,
                                    opusId: opusId,
                                    theme: theme,
                                    surfaceLuminance: getSurfaceLuminance,
                                  ),
                                )
                                .toList(),
                          );
                        }),
                        if (i < element.list!.children!.length - 1)
                          const TextSpan(text: '\n'),
                      ],
                    );
                  }).toList(),
                ),
              );
            case 5 when (element.list?.items?.isNotEmpty == true):
              return ManagedRichText(
                TextSpan(
                  children: element.list!.items!.mapIndexed((i, e) {
                    return TextSpan(
                      children: [
                        const WidgetSpan(
                          child: Icon(MdiIcons.circleMedium),
                          alignment: .middle,
                        ),
                        ...e.nodes!.map((item) {
                          if (item.word != null) {
                            return _getSpan(
                              item.word,
                              brightness: colorScheme.brightness,
                              surfaceLuminance: getSurfaceLuminance,
                              theme: theme,
                            );
                          }
                          if (item.rich case Rich(
                            :final text,
                            :final jumpUrl,
                          )) {
                            final hasUrl =
                                jumpUrl != null && jumpUrl.isNotEmpty;
                            return TextSpan(
                              text: '${hasUrl ? '\u{1F517}' : ''}$text',
                              recognizer: hasUrl
                                  ? (NoDeadlineTapGestureRecognizer()
                                      ..onTap = () =>
                                          PiliScheme.routePushFromUrl(jumpUrl))
                                  : null,
                              style: hasUrl
                                  ? TextStyle(color: colorScheme.primary)
                                  : null,
                            );
                          }
                          return const TextSpan();
                        }),
                        if (i < element.list!.items!.length - 1)
                          const TextSpan(text: '\n'),
                      ],
                    );
                  }).toList(),
                ),
              );
            case 6 when element.linkCard?.card?.type != null:
              double? height = cardHeight;
              final card = element.linkCard!.card!;
              final type = card.type;
              Widget child;
              switch (type) {
                case 'LINK_CARD_TYPE_UGC':
                  final ugc = card.ugc!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 104,
                        height: 65,
                        src: ugc.cover,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                ugc.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            Text(
                              ugc.descSecond!,
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_ITEM_NULL':
                  height = null;
                  final itemNull = card.itemNull!;
                  child = Text.rich(
                    TextSpan(
                      children: [
                        WidgetSpan(
                          alignment: .bottom,
                          child: Icon(
                            Icons.error,
                            size: 18,
                            color: colorScheme.outline,
                          ),
                        ),
                        TextSpan(
                          text: ' ${itemNull.text}(${card.oid})',
                        ),
                      ],
                    ),
                  );
                case 'LINK_CARD_TYPE_COMMON':
                  final common = card.common!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 104,
                        height: 65,
                        src: common.cover,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                common.title!,
                                maxLines: 1,
                                overflow: .ellipsis,
                              ),
                            ),
                            if (common.desc1 != null)
                              Text(
                                common.desc1!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                            if (common.desc2 != null)
                              Text(
                                common.desc2!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_LIVE':
                  final live = card.live!;
                  final liveState = live.liveState == 1;
                  child = Row(
                    spacing: 10,
                    children: [
                      Stack(
                        clipBehavior: .none,
                        children: [
                          NetworkImgLayer(
                            width: 104,
                            height: 65,
                            src: live.cover,
                            borderRadius: const .all(.circular(6)),
                          ),
                          PBadge(
                            top: 6,
                            right: 6,
                            text: liveState ? '直播中' : '直播结束',
                            type: liveState ? .primary : .gray,
                          ),
                        ],
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                live.title!,
                                maxLines: 1,
                                overflow: .ellipsis,
                              ),
                            ),
                            if (live.descFirst != null)
                              Text(
                                live.descFirst!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                            if (live.descSecond != null)
                              Text(
                                live.descSecond!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_OPUS':
                  final opus = card.opus!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 104,
                        height: 65,
                        src: opus.cover,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                opus.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            Text(
                              '${opus.authorName} · ${opus.statView ?? 0}阅读',
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_VOTE':
                  final vote = card.vote!;
                  child = Row(
                    spacing: 10,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: const .all(.circular(6)),
                          color: colorScheme.secondaryContainer,
                        ),
                        width: 70,
                        height: 50,
                        alignment: .center,
                        child: Icon(
                          Icons.bar_chart_rounded,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                vote.desc!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            Text(
                              '${vote.joinNum}人参与',
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_MUSIC':
                  final music = card.music!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 104,
                        height: 65,
                        src: music.cover,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                music.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            if (music.label != null)
                              Text(
                                music.label!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_GOODS':
                  height = null;
                  final goods = card.goods!;
                  child = Column(
                    children: goods.items!.map((e) {
                      Widget child = SizedBox(
                        height: cardHeight,
                        child: Row(
                          spacing: 10,
                          children: [
                            NetworkImgLayer(
                              width: 104,
                              height: 65,
                              src: e.cover,
                              borderRadius: const .all(.circular(6)),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: .start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      e.name!,
                                      maxLines: 1,
                                      overflow: .ellipsis,
                                    ),
                                  ),
                                  if (e.brief?.isNotEmpty == true)
                                    Text(
                                      e.brief!,
                                      maxLines: 1,
                                      overflow: .ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colorScheme.outline,
                                      ),
                                    ),
                                  if (e.price?.isNotEmpty == true)
                                    Text(
                                      '${e.price!}起',
                                      maxLines: 1,
                                      overflow: .ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colorScheme.outline,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                      if (e.jumpUrl?.isNotEmpty ?? false) {
                        return GestureDetector(
                          onTap: () => PiliScheme.routePushFromUrl(e.jumpUrl!),
                          child: child,
                        );
                      }
                      return child;
                    }).toList(),
                  );
                case "LINK_CARD_TYPE_EVA3_VIDEO":
                  final info = card.eva3Video!.info!;
                  Widget cover = NetworkImgLayer(
                    width: 104,
                    height: 65,
                    src: info.cover,
                    borderRadius: const .all(.circular(6)),
                  );
                  if (info.videoTs?.durationText != null) {
                    cover = Stack(
                      clipBehavior: .none,
                      children: [
                        cover,
                        PBadge(
                          right: 4,
                          bottom: 4,
                          type: .gray,
                          text: info.videoTs?.durationText,
                        ),
                      ],
                    );
                  }
                  child = Row(
                    spacing: 10,
                    children: [
                      cover,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                info.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            if (info.statInfos case final statInfos?
                                when statInfos.isNotEmpty)
                              Text(
                                statInfos.map((e) => e.text).join('    '),
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_OPUS":
                  final info = card.eva3Opus!.info!;
                  final cover = info.pics?.firstOrNull?.src;
                  child = Row(
                    spacing: 10,
                    children: [
                      if (cover != null && cover.isNotEmpty)
                        NetworkImgLayer(
                          width: 104,
                          height: 65,
                          src: cover,
                          borderRadius: const .all(.circular(6)),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                info.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            // if (info.content?.isNotEmpty ?? false)
                            //   Text(
                            //     info.content!,
                            //     maxLines: 1,
                            //     overflow: .ellipsis,
                            //     style: TextStyle(
                            //       fontSize: 13,
                            //       color: colorScheme.outline,
                            //     ),
                            //   ),
                            Text.rich(
                              TextSpan(
                                children:
                                    [
                                          if (info.badge != null)
                                            TextSpan(text: info.badge),
                                          if (info.authorName != null)
                                            TextSpan(
                                              text: 'UP: ${info.authorName!}',
                                            ),
                                          if (info.view != null)
                                            TextSpan(text: info.view!),
                                          if (info.reply != null)
                                            TextSpan(text: info.reply!),
                                        ]
                                        .expand((e) sync* {
                                          yield const TextSpan(
                                            text: ' ',
                                            style: TextStyle(height: 1),
                                          );
                                          yield e;
                                        })
                                        .skip(1)
                                        .toList(),
                              ),
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_USER":
                  height = null;
                  final info = card.eva3User!.info!;
                  final user = info.user!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 48,
                        height: 48,
                        type: .avatar,
                        src: user.face,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Text(
                              user.name!,
                              maxLines: 1,
                              overflow: .ellipsis,
                            ),
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: info.follower),
                                  const TextSpan(text: '   '),
                                  TextSpan(text: info.like),
                                ],
                              ),
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                            if (info.desc != null)
                              Text(
                                info.desc!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_TOY":
                  final info = card.eva3Toy!.info!;
                  final user = info.up!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 65,
                        height: 65,
                        src: info.poster,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          spacing: 2,
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                info.title!,
                                maxLines: 1,
                                overflow: .ellipsis,
                              ),
                            ),
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: user.name),
                                  const TextSpan(text: '   '),
                                  TextSpan(text: info.statText),
                                ],
                              ),
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_VOTE":
                  height = null;
                  final info = card.eva3Vote!.info!;
                  child = Row(
                    spacing: 10,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: colorScheme.surface,
                          borderRadius: const .all(.circular(8)),
                        ),
                        width: 60,
                        height: 42,
                        child: Icon(
                          Icons.bar_chart_rounded,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Text(
                              info.title!,
                              maxLines: 1,
                              overflow: .ellipsis,
                            ),
                            Text(
                              '${NumUtils.numFormat(info.joinNum)}人参与',
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_COMMENT":
                  height = null;
                  final comment = card.eva3Comment!.info!;
                  child = Text(
                    '${comment.linkShowText}:\n${comment.source!.desc}',
                  );
                default:
                  throw UnimplementedError(
                    '\nparaType: ${element.paraType},\ncard type: $type',
                  );
              }
              child = Padding(
                padding: const .all(8),
                child: SizedBox(height: height, child: child),
              );
              if (!(type == 'LINK_CARD_TYPE_ITEM_NULL' ||
                  type == 'LINK_CARD_TYPE_GOODS')) {
                child = InkWell(
                  onTap: () {
                    try {
                      switch (type) {
                        case 'LINK_CARD_TYPE_VOTE':
                          showVoteDialog(
                            context,
                            card.vote?.voteId ?? int.parse(card.oid!),
                          );
                          return;
                        case 'LINK_CARD_TYPE_EVA3_USER':
                          Get.toNamed(
                            '/member?mid=${card.eva3User!.info!.user!.mid}',
                          );
                          return;
                        case 'LINK_CARD_TYPE_EVA3_VOTE':
                          final id = card.eva3Vote!.info!.voteId!;
                          showVoteDialog(context, .parse(id));
                          return;
                      }

                      final url = switch (type) {
                        'LINK_CARD_TYPE_UGC' => card.ugc!.jumpUrl,
                        'LINK_CARD_TYPE_COMMON' => card.common!.jumpUrl,
                        'LINK_CARD_TYPE_LIVE' => card.live!.jumpUrl,
                        'LINK_CARD_TYPE_OPUS' => card.opus!.jumpUrl,
                        'LINK_CARD_TYPE_MUSIC' => card.music!.jumpUrl,
                        'LINK_CARD_TYPE_EVA3_VIDEO' =>
                          card.eva3Video!.info!.jumpUrl,
                        'LINK_CARD_TYPE_EVA3_OPUS' =>
                          card.eva3Opus!.info!.jumpUrl,
                        'LINK_CARD_TYPE_EVA3_TOY' =>
                          card.eva3Toy!.info!.jumpUri,
                        'LINK_CARD_TYPE_EVA3_COMMENT' =>
                          card.eva3Comment!.resourceUrl!,
                        _ => null,
                      };
                      if (url != null && url.isNotEmpty) {
                        PiliScheme.routePushFromUrl(url);
                      }
                    } catch (_) {}
                  },
                  borderRadius: const .all(.circular(8)),
                  child: child,
                );
              }
              return Material(
                color: cardColor,
                borderRadius: const .all(.circular(8)),
                child: child,
              );
            case 7 when (element.code != null):
              final code = element.code!;
              final content = code.content ?? '';
              final lang = code.lang;
              final normalizedLang = lang
                  ?.replaceAll('language-', '')
                  .replaceAll('like', '');
              final InlineSpan codeSpan;
              if (lang != null &&
                  lang.isNotEmpty &&
                  normalizedLang != null &&
                  normalizedLang.isNotEmpty) {
                codeSpan = _getHighlightedCodeSpan(
                  content,
                  lang,
                  normalizedLang,
                  isDarkMode,
                );
              } else {
                codeSpan = TextSpan(text: content);
              }
              return Container(
                padding: const .all(12),
                decoration: BoxDecoration(
                  borderRadius: const .all(.circular(8)),
                  color: cardColor,
                ),
                width: .infinity,
                child: Text.rich(codeSpan),
              );
            case 8 when (element.heading?.nodes?.isNotEmpty == true):
              return ManagedRichText(
                TextSpan(
                  children: element.heading!.nodes!
                      .map(
                        (e) => _node2Widget(
                          item: e,
                          opusId: opusId,
                          theme: theme,
                          surfaceLuminance: getSurfaceLuminance,
                        ),
                      )
                      .toList(),
                ),
              );
            default:
              if (kDebugMode) debugPrint('unknown type ${element.paraType}');
              if (element.text?.nodes?.isNotEmpty == true) {
                return Text.rich(
                  textAlign: element.align == 1 ? .center : null,
                  TextSpan(
                    children: element.text!.nodes!
                        .map<TextSpan>(
                          (item) => _getSpan(
                            item.word,
                            brightness: colorScheme.brightness,
                            surfaceLuminance: getSurfaceLuminance,
                            theme: theme,
                          ),
                        )
                        .toList(),
                  ),
                );
              }

              return Text(
                '不支持的类型 (${element.paraType})',
                style: TextStyle(
                  fontWeight: theme.bold,
                  color: Colors.red,
                ),
              );
          }
        } catch (e, s) {
          return Text(
            '错误的类型 $e${kDebugMode ? '\n$s' : ''}',
            style: TextStyle(
              fontWeight: theme.bold,
              color: Colors.red,
            ),
          );
        }
      },
      separatorBuilder: (context, index) => const SizedBox(height: 10),
    );
  }
}

Widget moduleBlockedItem(
  BuildContext context,
  ColorScheme colorScheme,
  ModuleBlocked moduleBlocked,
) {
  late final isDarkMode = colorScheme.isDark;

  final isType1 = moduleBlocked.blockedType == 1;
  final capOhosDpr =
      PlatformUtils.isOhos &&
      MediaQuery.devicePixelRatioOf(context) > OpusContent._kOhosMaxImageDpr;
  final cappedMediaQuery = capOhosDpr
      ? MediaQuery.of(context).copyWith(
          devicePixelRatio: OpusContent._kOhosMaxImageDpr,
        )
      : null;
  final bgImg = moduleBlocked.bgImg;
  final icon = moduleBlocked.icon;
  final button = moduleBlocked.button;
  final title = moduleBlocked.title;
  final hintMessage = moduleBlocked.hintMessage;
  Widget? backgroundWidget;
  if (bgImg != null) {
    final bgUrl = isDarkMode
        ? (bgImg.imgDark?.isNotEmpty == true ? bgImg.imgDark : bgImg.imgDay)
        : (bgImg.imgDay?.isNotEmpty == true ? bgImg.imgDay : bgImg.imgDark);
    if (bgUrl != null && bgUrl.isNotEmpty) {
      backgroundWidget = CachedNetworkImage(
        fit: .fill,
        gaplessPlayback: true,
        imageUrl: ImageUtils.thumbnailUrl(bgUrl),
      );
      if (cappedMediaQuery != null) {
        backgroundWidget = MediaQuery(
          data: cappedMediaQuery,
          child: backgroundWidget,
        );
      }
    }
  }
  Widget? iconWidget;
  if (icon != null) {
    final iconUrl = isDarkMode
        ? (icon.imgDark?.isNotEmpty == true ? icon.imgDark : icon.imgDay)
        : (icon.imgDay?.isNotEmpty == true ? icon.imgDay : icon.imgDark);
    if (iconUrl != null && iconUrl.isNotEmpty) {
      iconWidget = CachedNetworkImage(
        fit: .contain,
        gaplessPlayback: true,
        imageUrl: ImageUtils.thumbnailUrl(iconUrl),
      );
      if (cappedMediaQuery != null) {
        iconWidget = MediaQuery(
          data: cappedMediaQuery,
          child: iconWidget,
        );
      }
    }
  }
  Widget? buttonIconWidget;
  if (button?.icon?.isNotEmpty == true) {
    buttonIconWidget = CachedNetworkImage(
      height: 16,
      isCacheWidth: false,
      gaplessPlayback: true,
      color: Colors.white,
      imageUrl: ImageUtils.safeThumbnailUrl(button!.icon),
    );
    if (cappedMediaQuery != null) {
      buttonIconWidget = MediaQuery(
        data: cappedMediaQuery,
        child: buttonIconWidget,
      );
    }
  }
  return DynBlockedLayout(
    blockedType: moduleBlocked.blockedType,
    backgroundColor: isDarkMode
        ? colorScheme.surfaceContainerHighest
        : colorScheme.surfaceContainerHigh,
    background: backgroundWidget,
    icon: iconWidget,
    title: !isType1 && title != null ? Text(title) : null,
    subtitle: hintMessage == null
        ? null
        : Text(
            hintMessage,
            textAlign: isType1 ? .center : null,
            style: TextStyle(
              fontSize: isType1 ? null : 13,
              color: colorScheme.outline,
            ),
          ),
    button: button == null
        ? null
        : FilledButton.tonal(
            style: ButtonStyle(
              tapTargetSize: .shrinkWrap,
              visualDensity: isType1
                  ? const VisualDensity(vertical: -2.5)
                  : const VisualDensity(vertical: -3, horizontal: -4),
              shape: isType1
                  ? null
                  : const WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: .all(.circular(6)),
                      ),
                    ),
              padding: isType1
                  ? null
                  : const WidgetStatePropertyAll(.symmetric(horizontal: 10)),
              overlayColor: overlayColor(Colors.white),
              foregroundColor: const WidgetStatePropertyAll(Colors.white),
              backgroundColor: WidgetStatePropertyAll(colorScheme.btnColor),
            ),
            onPressed: () {
              final jumpUrl = button.jumpUrl;
              if (jumpUrl != null && jumpUrl.isNotEmpty) {
                PiliScheme.routePushFromUrl(jumpUrl);
              }
            },
            child: Row(
              mainAxisSize: .min,
              children: [
                ?buttonIconWidget,
                Text(button.text ?? ''),
              ],
            ),
          ),
  );
}

Widget opusCollection(ColorScheme colorScheme, ModuleCollection item) {
  return Padding(
    padding: const .only(bottom: 10),
    child: Material(
      borderRadius: const .all(.circular(8)),
      color: colorScheme.surface == Colors.black
          ? colorScheme.surfaceContainerHigh
          : colorScheme.onInverseSurface,
      child: InkWell(
        borderRadius: const .all(.circular(8)),
        onTap: item.id == null
            ? null
            : () => Get.toNamed(
                '/articleList',
                parameters: {'id': '${item.id}'},
              ),
        child: Padding(
          padding: const .all(10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .start,
                  children: [
                    Text(item.title ?? ''),
                    Text.rich(
                      TextSpan(
                        children: [
                          WidgetSpan(
                            alignment: .middle,
                            child: Icon(
                              size: 18,
                              Icons.article_outlined,
                              color: colorScheme.outline,
                            ),
                          ),
                          TextSpan(
                            text: '${item.name} · ${item.count}',
                            style: TextStyle(
                              fontSize: 13,
                              color: colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.keyboard_arrow_right,
                color: colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
