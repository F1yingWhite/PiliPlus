import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_html/flutter_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:material_ui/material_ui.dart';

final _heightRegex = RegExp(r'max-height:(\d+)px');
const double _kOhosMaxImageDpr = 2.25;
const int _kMaxUnboundedImageHeight = 2048;

final List<HtmlExtension> _sharedHtmlExtensions = [
  TagExtension(
    tagsToExtend: const <String>{'img'},
    builder: (ExtensionContext extensionContext) {
      try {
        final Map<String, String> attributes = extensionContext.attributes;
        String? rawUrl = attributes['src'] ?? attributes['data-src'];
        if (rawUrl == null || rawUrl.isEmpty) {
          return const SizedBox.shrink();
        }
        final String imgUrl = rawUrl.contains('@')
            ? rawUrl.split('@').first
            : rawUrl;
        final bool isEmote = imgUrl.contains('/emote/');
        final bool isMall = imgUrl.contains('/mall/');
        if (isMall) {
          return const SizedBox.shrink();
        }

        final ctx = extensionContext.buildContext;
        final rawDpr = ctx != null ? MediaQuery.devicePixelRatioOf(ctx) : 2.0;
        final effectiveDpr = PlatformUtils.isOhos
            ? rawDpr.clamp(1.0, _kOhosMaxImageDpr)
            : rawDpr;
        final capOhosDpr = effectiveDpr != rawDpr;
        final screenW = ctx != null ? MediaQuery.sizeOf(ctx).width : 400.0;
        final maxDecodeW = (screenW * effectiveDpr).ceil().clamp(64, 2048);

        String? clazz = attributes['class'];
        String? height = _heightRegex
            .firstMatch('${attributes['style']}')
            ?.group(1);
        if (clazz?.contains('cut-off') == true || height != null) {
          final parsedHeight = height != null ? double.tryParse(height) : null;
          if (parsedHeight != null) {
            Widget img = CachedNetworkImage(
              gaplessPlayback: true,
              height: parsedHeight,
              isCacheWidth: false,
              imageUrl: ImageUtils.thumbnailUrl(imgUrl),
              fit: .contain,
            );
            if (capOhosDpr && ctx != null) {
              img = MediaQuery(
                data: MediaQuery.of(ctx).copyWith(
                  devicePixelRatio: _kOhosMaxImageDpr,
                ),
                child: img,
              );
            }
            return img;
          }
          return Image(
            image: ResizeImage(
              CachedNetworkImageProvider(ImageUtils.thumbnailUrl(imgUrl)),
              width: maxDecodeW,
              height: _kMaxUnboundedImageHeight,
              policy: ResizeImagePolicy.fit,
            ),
            gaplessPlayback: true,
            filterQuality: .low,
            fit: .contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
        }
        if (isEmote) {
          const size = 22.0;
          return CachedNetworkImage(
            width: size,
            height: size,
            gaplessPlayback: true,
            imageUrl: ImageUtils.thumbnailUrl(imgUrl, quality: 60),
            fadeInDuration: const Duration(milliseconds: 120),
            fadeOutDuration: const Duration(milliseconds: 120),
            placeholder: (context, url) => Image.asset(
              Assets.loading,
              gaplessPlayback: true,
              cacheWidth: 64,
            ),
          );
        }
        final heroSuffix = '_${extensionContext.element.hashCode}';
        final Widget img = Image(
          image: ResizeImage(
            CachedNetworkImageProvider(
              ImageUtils.thumbnailUrl(imgUrl, quality: 60),
            ),
            width: maxDecodeW,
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
        return GestureDetector(
          onTap: () => PageUtils.imageView(
            imgList: [SourceModel(url: imgUrl)],
            quality: 60,
            tag: heroSuffix,
          ),
          child: fromHero(
            tag: '$imgUrl$heroSuffix',
            child: img,
          ),
        );
      } catch (err) {
        if (kDebugMode) debugPrint('错误的HTML: $err');
        return const SizedBox.shrink();
      }
    },
  ),
];

(Color, FontWeight)? _cachedStyleKey;
Map<String, Style>? _cachedHtmlStyle;

Map<String, Style> _resolveHtmlStyle(Color primary, FontWeight bold) {
  final key = (primary, bold);
  if (_cachedStyleKey == key && _cachedHtmlStyle != null) {
    return _cachedHtmlStyle!;
  }
  _cachedStyleKey = key;
  return _cachedHtmlStyle = {
    'html': Style(
      fontSize: FontSize(16),
      lineHeight: .percent(160),
      letterSpacing: 0.3,
    ),
    'body': Style(margin: .zero, padding: .zero),
    'a': Style(
      color: primary,
      textDecoration: .none,
    ),
    'br': Style(
      lineHeight: .percent(-1),
    ),
    'p': Style(
      margin: .only(bottom: 4),
    ),
    'span': Style(
      fontSize: .large,
      height: Height(1.8),
    ),
    'div': Style(height: .auto()),
    'li > p': Style(
      display: .inline,
    ),
    'li': Style(
      padding: .only(bottom: 4),
      textAlign: .justify,
    ),
    'img': Style(margin: .only(top: 4, bottom: 4)),
    'h1,h2': Style(
      fontSize: .xLarge,
      fontWeight: bold,
      margin: .only(bottom: 8),
    ),
    'h3,h4,h5': Style(
      fontSize: FontSize(16),
      fontWeight: bold,
      margin: .only(bottom: 4),
    ),
    'figcaption': Style(
      fontSize: .large,
      textAlign: .center,
    ),
    'strong': Style(fontWeight: bold),
    'figure': Style(
      margin: .zero,
    ),
  };
}

Widget htmlRender({
  required BuildContext context,
  dom.Element? element,
  String? html,
  int? imgCount,
  List<String>? imgList,
}) {
  final theme = Theme.of(context);
  final style = _resolveHtmlStyle(theme.colorScheme.primary, theme.bold);
  return element != null
      ? Html.fromElement(
          documentElement: element,
          extensions: _sharedHtmlExtensions,
          style: style,
        )
      : Html(
          data: html,
          extensions: _sharedHtmlExtensions,
          style: style,
        );
}
