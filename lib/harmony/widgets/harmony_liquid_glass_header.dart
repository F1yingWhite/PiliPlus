import 'dart:ui' show ImageFilter;

import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Reusable HarmonyOS 7 frosted liquid-glass pill/capsule surface ported from
/// `GlassCapsuleSurface` in `ImmersiveSurfaces.ets`.
///
/// Renders a true `BackdropFilter` frosted glass surface with specular top
/// sheen, hairline glass border, and floating elevation shadow, degrading
/// gracefully to a crisp solid HDS surface when [glassEnabled] is false.
class HarmonyGlassCapsule extends StatelessWidget {
  const HarmonyGlassCapsule({
    super.key,
    required this.height,
    this.width,
    this.clearSurface = true,
    this.glassEnabled,
    this.borderRadius,
    this.padding,
    this.child,
  });

  final double height;
  final double? width;
  final bool clearSurface;
  final bool? glassEnabled;
  final double? borderRadius;
  final EdgeInsetsGeometry? padding;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassOn = glassEnabled ?? HarmonyPlatform.glassEnabled.value;
    final radius = borderRadius ?? (height / 2.0);
    final shapeRadius = BorderRadius.circular(radius);

    final shadows = clearSurface
        ? HarmonySurfaceTokens.floatingShadow(isDark)
        : <BoxShadow>[
            BoxShadow(
              blurRadius: 8.0,
              color: isDark ? const Color(0x33000000) : const Color(0x120F172A),
              offset: const Offset(0.0, 2.0),
            ),
          ];

    final borderWidth = clearSurface ? 0.85 : 0.75;
    final borderColor = glassOn
        ? HarmonySurfaceTokens.glassBorder(isDark)
        : HarmonySurfaceTokens.cardBorder(isDark);

    Widget surface;
    if (glassOn) {
      final sigma = clearSurface
          ? HarmonySurfaceTokens.glassCapsuleClearBlurSigma
          : HarmonySurfaceTokens.glassCapsuleBlurSigma;
      surface = ClipRRect(
        borderRadius: shapeRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: HarmonySurfaceTokens.glassCapsuleTint(
                isDark,
                clearSurface: clearSurface,
              ),
              borderRadius: shapeRadius,
              border: Border.all(color: borderColor, width: borderWidth),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: HarmonySurfaceTokens.glassTopHighlightColors(isDark),
                stops: HarmonySurfaceTokens.glassTopHighlightStops,
              ),
            ),
            child: _paddedChild(),
          ),
        ),
      );
    } else {
      surface = DecoratedBox(
        decoration: BoxDecoration(
          color: clearSurface
              ? HarmonySurfaceTokens.cardBg(isDark)
              : HarmonySurfaceTokens.insetBg(isDark),
          borderRadius: shapeRadius,
          border: Border.all(color: borderColor, width: borderWidth),
        ),
        child: _paddedChild(),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: shapeRadius, boxShadow: shadows),
      child: SizedBox(width: width, height: height, child: surface),
    );
  }

  Widget? _paddedChild() {
    if (child == null) return null;
    if (padding == null) return child;
    return Padding(padding: padding!, child: child);
  }
}

/// Protective top mist or frosted edge mask ported from `HeaderBackdrop`
/// (`GlassHeaderBar.ets`) and `ImmersiveEdgeMask` (`ImmersiveSurfaces.ets`).
class HarmonyHeaderBackdrop extends StatelessWidget {
  const HarmonyHeaderBackdrop({
    super.key,
    this.statusBarInset,
    this.withChannels = true,
    this.clearSurface = true,
    this.fade = 0.0,
    this.glassEnabled,
    this.transitionHeight = 16.0,
  });

  final double? statusBarInset;
  final bool withChannels;
  final bool clearSurface;

  /// Scroll collapse progress in `[0.0, 1.0]` (`AppTheme.KEY_HEADER_FADE`).
  final double fade;
  final bool? glassEnabled;
  final double transitionHeight;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassOn = glassEnabled ?? HarmonyPlatform.glassEnabled.value;
    final topInset = statusBarInset ?? MediaQuery.viewPaddingOf(context).top;
    final clampedFade = fade.clamp(0.0, 1.0);

    final fullHeight =
        topInset + (withChannels ? (clearSurface ? 104.0 : 114.0) : 72.0);
    final travel = withChannels ? (clearSurface ? 47.0 : 54.0) : 26.0;
    final collapseOffset = travel * clampedFade;

    Widget backdrop;
    if (clearSurface) {
      backdrop = SizedBox(
        width: double.infinity,
        height: topInset + (glassOn ? 88.0 : 96.0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: HarmonySurfaceTokens.topMistColors(
                isDark,
                glassOn: glassOn,
              ),
              stops: HarmonySurfaceTokens.topMistStops(glassOn: glassOn),
            ),
          ),
        ),
      );
    } else {
      final tail = transitionHeight.clamp(0.0, fullHeight);
      final bodyHeight = (fullHeight - tail).clamp(0.0, fullHeight);
      final maskColors = isDark
          ? const <Color>[
              Color(0x18000000),
              Color(0x3D000000),
              Color(0x7A000000),
              Color(0xBF000000),
            ]
          : const <Color>[
              Color(0x18F2F5FA),
              Color(0x3DF2F5FA),
              Color(0x7AF2F5FA),
              Color(0xBFF2F5FA),
            ];
      final tailColors = isDark
          ? const <Color>[
              Color(0xFF000000),
              Color(0xB8000000),
              Color(0x24000000),
              Color(0x00000000),
            ]
          : const <Color>[
              Color(0xFFF2F4F7),
              Color(0xB8F2F4F7),
              Color(0x24F2F4F7),
              Color(0x00F2F4F7),
            ];

      Widget body = DecoratedBox(
        decoration: BoxDecoration(
          color: glassOn
              ? (isDark ? const Color(0x1F0B0E14) : const Color(0x22F2F5FA))
              : HarmonySurfaceTokens.pageBg(isDark),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: maskColors,
            stops: const <double>[0.0, 0.48, 0.82, 1.0],
          ),
        ),
      );
      if (glassOn) {
        body = ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: HarmonySurfaceTokens.edgeMaskBlurSigma,
              sigmaY: HarmonySurfaceTokens.edgeMaskBlurSigma,
            ),
            child: body,
          ),
        );
      }

      backdrop = Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(width: double.infinity, height: bodyHeight, child: body),
          if (tail > 0.0)
            SizedBox(
              width: double.infinity,
              height: tail,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: tailColors,
                    stops: const <double>[0.0, 0.30, 0.72, 1.0],
                  ),
                ),
              ),
            ),
        ],
      );
    }

    return IgnorePointer(
      child: Transform.translate(
        offset: Offset(0.0, -collapseOffset),
        child: SizedBox(
          width: double.infinity,
          height: fullHeight,
          child: Align(alignment: Alignment.topCenter, child: backdrop),
        ),
      ),
    );
  }
}

/// Circular liquid-glass message bell button with unread badge ported from
/// `HeaderMessageButton` (`GlassHeaderBar.ets`).
class HarmonyHeaderMessageButton extends StatelessWidget {
  const HarmonyHeaderMessageButton({
    super.key,
    this.unreadCount = 0,
    this.buttonSize = 36.0,
    this.accentColor,
    this.glassEnabled,
    this.onTap,
  });

  final int unreadCount;
  final double buttonSize;
  final Color? accentColor;
  final bool? glassEnabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = accentColor ?? theme.colorScheme.primary;
    final hasUnread = unreadCount > 0;
    final iconColor = hasUnread
        ? accent
        : (isDark ? const Color(0xFFE8EDF5) : const Color(0xFF1E293B));

    return HarmonyPressable(
      onTap: onTap,
      pressedScale: HarmonyMotionTokens.pressScaleIcon,
      pressedOpacity: 0.84,
      semanticLabel: hasUnread ? '消息，$unreadCount 条未读' : '消息',
      child: SizedBox(
        width: buttonSize,
        height: buttonSize,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: <Widget>[
            HarmonyGlassCapsule(
              height: buttonSize,
              width: buttonSize,
              clearSurface: true,
              glassEnabled: glassEnabled,
              child: Center(
                child: Icon(
                  Icons.notifications_none_rounded,
                  size: 18.5,
                  color: iconColor,
                ),
              ),
            ),
            if (hasUnread)
              Positioned(
                right: -3.0,
                top: -3.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: HarmonyColorUtil.danger,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(HarmonySurfaceTokens.radiusPill),
                    ),
                    border: Border.all(
                      width: 1.5,
                      color: isDark
                          ? const Color(0xFF16171B)
                          : const Color(0xFFFFFFFF),
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        blurRadius: 6.0,
                        color: HarmonyColorUtil.withByteAlpha(
                          HarmonyColorUtil.danger,
                          isDark ? 0x7A : 0x55,
                        ),
                        offset: const Offset(0.0, 1.0),
                      ),
                    ],
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 16.0,
                      minHeight: 16.0,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4.5,
                        vertical: 1.0,
                      ),
                      child: Center(
                        child: Text(
                          unreadCount > 99 ? '99+' : '$unreadCount',
                          style: const TextStyle(
                            fontSize: 9.0,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFFFFFF),
                            height: 1.1,
                            fontFeatures:
                                HarmonyTypographyTokens.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Top liquid-glass header bar (Avatar + wide Search Capsule) ported from
/// `GlassHeaderBar.ets`.
///
/// Supports handedness reordering (`isLeftHanded`), smooth scroll collapse
/// (`fade` in `[0, 1]`), and optional backdrop rendering.
class HarmonyLiquidGlassHeader extends StatelessWidget {
  const HarmonyLiquidGlassHeader({
    super.key,
    this.searchHint = '搜视频、番剧或 UP 主',
    this.actionLabel = '搜索',
    this.avatar,
    this.avatarUrl,
    this.isLeftHanded = false,
    this.clearSurface = true,
    this.backdropInContent = false,
    this.fade = 0.0,
    this.glassEnabled,
    this.onSearchTap,
    this.onAvatarTap,
    this.trailing,
  });

  final String searchHint;
  final String actionLabel;
  final Widget? avatar;
  final String? avatarUrl;
  final bool isLeftHanded;
  final bool clearSurface;
  final bool backdropInContent;
  final double fade;
  final bool? glassEnabled;
  final VoidCallback? onSearchTap;
  final VoidCallback? onAvatarTap;
  final Widget? trailing;

  double get _barHeight => clearSurface
      ? HarmonyLayoutTokens.headerClearBarHeight
      : HarmonyLayoutTokens.headerCompactBarHeight;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final clampedFade = fade.clamp(0.0, 1.0);
    final contentOpacity = (1.0 - (clampedFade / 0.65).clamp(0.0, 1.0)).clamp(
      0.0,
      1.0,
    );
    final totalHeight = topInset + (clearSurface ? 52.0 : 46.0);
    final hPadding = clearSurface ? 16.0 : 20.0;
    final gap = clearSurface ? 10.0 : 6.0;

    final avatarWidget = _buildAvatarEntry(isDark, clampedFade);
    final searchWidget = Expanded(
      child: _buildSearchCapsule(
        isDark: isDark,
        clampedFade: clampedFade,
        contentOpacity: contentOpacity,
      ),
    );

    final rowChildren = <Widget>[
      if (isLeftHanded) ...<Widget>[
        searchWidget,
        SizedBox(width: gap),
        avatarWidget,
      ] else ...<Widget>[avatarWidget, SizedBox(width: gap), searchWidget],
      if (trailing != null) ...<Widget>[SizedBox(width: gap), trailing!],
    ];

    return SizedBox(
      width: double.infinity,
      height: totalHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topLeft,
        children: <Widget>[
          if (!backdropInContent)
            HarmonyHeaderBackdrop(
              statusBarInset: topInset,
              withChannels: false,
              clearSurface: clearSurface,
              fade: clampedFade,
              glassEnabled: glassEnabled,
            ),
          Positioned(
            left: hPadding,
            right: hPadding,
            top: topInset + (clearSurface ? 8.0 : 10.0),
            height: _barHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: rowChildren,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchCapsule({
    required bool isDark,
    required double clampedFade,
    required double contentOpacity,
  }) {
    final translateY = (clearSurface ? -52.0 : -54.0) * clampedFade;
    return IgnorePointer(
      ignoring: clampedFade >= 0.65,
      child: Transform.translate(
        offset: Offset(0.0, translateY),
        child: Opacity(
          opacity: contentOpacity,
          child: HarmonyPressable(
            onTap: onSearchTap,
            pressedScale: HarmonySurfaceTokens.pressScaleValue,
            pressedOpacity: 0.88,
            semanticLabel: '搜索：$searchHint',
            child: HarmonyGlassCapsule(
              height: _barHeight,
              clearSurface: clearSurface,
              glassEnabled: glassEnabled,
              padding: const EdgeInsets.only(left: 14.0, right: 16.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    Icons.search_rounded,
                    size: 18.0,
                    color:
                        (isDark
                                ? const Color(0xFFE2E8F0)
                                : const Color(0xFF334155))
                            .withValues(alpha: 0.82),
                  ),
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: Text(
                      searchHint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0.15,
                        color: isDark
                            ? const Color(0xFFDCE3EE)
                            : const Color(0xFF334155),
                      ),
                    ),
                  ),
                  Container(
                    width: 0.8,
                    height: 16.0,
                    margin: const EdgeInsets.only(left: 10.0, right: 12.0),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0x3DFFFFFF)
                          : const Color(0x2B0F172A),
                      borderRadius: const BorderRadius.all(
                        Radius.circular(0.4),
                      ),
                    ),
                  ),
                  Text(
                    actionLabel,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? const Color(0xFFF5F7FA)
                          : const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatarEntry(bool isDark, double clampedFade) {
    final translateY = (clearSurface ? 0.0 : -5.5) * clampedFade;
    final borderColor = isDark
        ? const Color(0x4DFFFFFF)
        : const Color(0xCCFFFFFF);
    final shadow = clearSurface
        ? BoxShadow(
            blurRadius: 14.0,
            color: isDark ? const Color(0x59000000) : const Color(0x240F172A),
            offset: const Offset(0.0, 4.0),
          )
        : BoxShadow(
            blurRadius: 6.0,
            color: isDark ? const Color(0x29000000) : const Color(0x0A0F172A),
            offset: const Offset(0.0, 2.0),
          );

    Widget avatarContent;
    if (avatar != null) {
      avatarContent = avatar!;
    } else if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      avatarContent = Image.network(
        avatarUrl!,
        width: _barHeight,
        height: _barHeight,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackAvatar(isDark),
      );
    } else {
      avatarContent = _fallbackAvatar(isDark);
    }

    return Transform.translate(
      offset: Offset(0.0, translateY),
      child: HarmonyPressable(
        onTap: onAvatarTap,
        pressedScale: HarmonyMotionTokens.pressScaleIcon,
        pressedOpacity: HarmonyMotionTokens.pressOpacity,
        semanticLabel: '个人中心',
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: borderColor, width: 1.1),
            boxShadow: <BoxShadow>[shadow],
          ),
          child: SizedBox(
            width: _barHeight,
            height: _barHeight,
            child: ClipOval(child: avatarContent),
          ),
        ),
      ),
    );
  }

  Widget _fallbackAvatar(bool isDark) {
    return ColoredBox(
      color: HarmonySurfaceTokens.insetBg(isDark),
      child: Icon(
        Icons.person_rounded,
        size: _barHeight * 0.52,
        color: HarmonyTypographyTokens.metadata(isDark),
      ),
    );
  }
}

/// Reusable frosted liquid-glass [PreferredSizeWidget] app bar for secondary
/// HarmonyOS pages (floating back glass circle + editorial title + actions).
class HarmonyLiquidGlassAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const HarmonyLiquidGlassAppBar({
    super.key,
    this.title,
    this.titleWidget,
    this.leading,
    this.actions,
    this.centerTitle = false,
    this.toolbarHeight = 52.0,
    this.glassEnabled,
    this.onBack,
  });

  final String? title;
  final Widget? titleWidget;
  final Widget? leading;
  final List<Widget>? actions;
  final bool centerTitle;
  final double toolbarHeight;
  final bool? glassEnabled;
  final VoidCallback? onBack;

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassOn = glassEnabled ?? HarmonyPlatform.glassEnabled.value;
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final canPop = Navigator.maybeOf(context)?.canPop() ?? false;

    final Widget? resolvedLeading =
        leading ??
        (canPop || onBack != null
            ? HarmonyPressable(
                onTap: onBack ?? () => Navigator.maybeOf(context)?.maybePop(),
                pressedScale: HarmonyMotionTokens.pressScaleIcon,
                pressedOpacity: HarmonyMotionTokens.pressOpacityIcon,
                semanticLabel: '返回',
                child: HarmonyGlassCapsule(
                  height: 36.0,
                  width: 36.0,
                  clearSurface: true,
                  glassEnabled: glassOn,
                  child: Center(
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 16.0,
                      color: HarmonyTypographyTokens.primary(isDark),
                    ),
                  ),
                ),
              )
            : null);

    final Widget? resolvedTitle =
        titleWidget ??
        (title != null
            ? Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: HarmonyTypographyTokens.title,
                  height: HarmonyTypographyTokens.titleHeightRatio,
                  fontWeight: FontWeight.w600,
                  color: HarmonyTypographyTokens.primary(isDark),
                ),
              )
            : null);

    Widget bar = Padding(
      padding: EdgeInsets.only(
        top: topInset,
        left: HarmonySurfaceTokens.pagePadding,
        right: HarmonySurfaceTokens.pagePadding,
      ),
      child: SizedBox(
        height: toolbarHeight,
        child: NavigationToolbar(
          leading: resolvedLeading,
          middle: resolvedTitle,
          trailing: actions == null || actions!.isEmpty
              ? null
              : Row(mainAxisSize: MainAxisSize.min, children: actions!),
          centerMiddle: centerTitle,
          middleSpacing: 12.0,
        ),
      ),
    );

    if (glassOn) {
      bar = ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: HarmonySurfaceTokens.glassCapsuleBlurSigma,
            sigmaY: HarmonySurfaceTokens.glassCapsuleBlurSigma,
          ),
          child: ColoredBox(
            color: HarmonySurfaceTokens.glassBg(isDark).withValues(alpha: 0.72),
            child: bar,
          ),
        ),
      );
    } else {
      bar = ColoredBox(color: HarmonySurfaceTokens.pageBg(isDark), child: bar);
    }

    return bar;
  }
}
