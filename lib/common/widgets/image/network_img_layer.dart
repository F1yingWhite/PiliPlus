import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/models/common/image_type.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

const double _ohosMaxImageDpr = 2.25;

class NetworkImgLayer extends StatelessWidget {
  const NetworkImgLayer({
    super.key,
    required this.src,
    required double this.width,
    required double this.height,
    this.type = .def,
    this.fadeInDuration = const Duration(milliseconds: 160),
    this.quality = 10,
    this.borderRadius = Style.mdRadius,
    this.placeHolder,
    this.fit = .cover,
    this.alignment = .center,
    this.isCacheWidth = true,
    this.color,
    this.colorBlendMode,
  });

  const NetworkImgLayer.adaptive({
    super.key,
    required this.src,
    this.type = .def,
    this.fadeInDuration = const Duration(milliseconds: 160),
    this.quality = 10,
    this.borderRadius = Style.mdRadius,
    this.placeHolder,
    this.fit = .cover,
    this.alignment = .center,
    this.isCacheWidth = true,
    this.color,
    this.colorBlendMode,
  }) : width = null,
       height = null;

  final String? src;
  final double? width;
  final double? height;
  final ImageType type;
  final Duration fadeInDuration;
  final int quality;
  final BorderRadius borderRadius;
  final ValueGetter<Widget?>? placeHolder;
  final BoxFit fit;
  final Alignment alignment;
  final bool isCacheWidth;
  final Color? color;
  final BlendMode? colorBlendMode;

  static Color? reduceLuxColor = Pref.reduceLuxColor;
  static bool reduce = false;

  @override
  Widget build(BuildContext context) {
    final isEmote = type == .emote;
    final isAvatar = type == .avatar;
    if (src?.isNotEmpty == true) {
      Widget child = _buildImage(context, isEmote: isEmote, isAvatar: isAvatar);
      if (isEmote) {
        return child;
      } else if (isAvatar) {
        return ClipOval(child: child);
      } else if (borderRadius == BorderRadius.zero) {
        return child;
      } else {
        return ClipRRect(borderRadius: borderRadius, child: child);
      }
    } else {
      return placeHolder?.call() ??
          _placeholder(context, isEmote: isEmote, isAvatar: isAvatar);
    }
  }

  Widget _buildImage(
    BuildContext context, {
    required bool isEmote,
    required bool isAvatar,
  }) {
    final image = CachedNetworkImage(
      gaplessPlayback: true,
      isCacheWidth: isCacheWidth,
      imageUrl: ImageUtils.thumbnailUrl(src, quality: quality),
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      fadeInDuration: fadeInDuration,
      filterQuality: .low,
      placeholder: (_, _) => placeHolder != null
          ? placeHolder!()
          : _placeholder(
              context,
              isEmote: isEmote,
              isAvatar: isAvatar,
              clippedByParent: true,
            ),
      errorBuilder: (_, _, _) => _placeholder(
        context,
        isEmote: isEmote,
        isAvatar: isAvatar,
        clippedByParent: true,
      ),
      colorBlendMode: colorBlendMode ?? (reduce ? .modulate : null),
      color: color ?? (reduce ? reduceLuxColor : null),
    );
    if (PlatformUtils.isOhos) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      if (dpr > _ohosMaxImageDpr) {
        return MediaQuery(
          data: const MediaQueryData(devicePixelRatio: _ohosMaxImageDpr),
          child: image,
        );
      }
    }
    return image;
  }

  Widget _placeholder(
    BuildContext context, {
    required bool isEmote,
    required bool isAvatar,
    bool clippedByParent = false,
  }) {
    final colorScheme = ColorScheme.of(context);
    final isDark = colorScheme.brightness == Brightness.dark;
    final placeholderColor = isDark && colorScheme.surface == Colors.black
        ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
        : colorScheme.onInverseSurface.withValues(
            alpha: isDark ? 0.65 : 0.4,
          );
    final skipClip =
        isEmote || clippedByParent || (!isAvatar && borderRadius == BorderRadius.zero);
    return Container(
      width: width,
      height: height,
      clipBehavior: skipClip ? .none : .antiAlias,
      decoration: BoxDecoration(
        shape: !clippedByParent && isAvatar ? .circle : .rectangle,
        color: placeholderColor,
        borderRadius: skipClip || isAvatar ? null : borderRadius,
      ),
      child: Image.asset(
        gaplessPlayback: true,
        isAvatar ? Assets.avatarPlaceHolder : Assets.loading,
        width: width,
        height: height,
        cacheWidth: width?.cacheSize(context) ?? 120,
        opacity: isDark && !isAvatar
            ? const AlwaysStoppedAnimation(0.55)
            : null,
        colorBlendMode: reduce ? .modulate : null,
        color: reduce ? reduceLuxColor : null,
      ),
    );
  }
}
