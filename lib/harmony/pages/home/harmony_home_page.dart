import 'dart:async' show StreamSubscription;
import 'dart:ui' show ImageFilter;

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/harmony/adapters/harmony_home_adapter.dart';
import 'package:PiliPlus/harmony/harmony_native_chrome.dart';
import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/harmony/widgets/harmony_liquid_glass_header.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/image_type.dart';
import 'package:PiliPlus/pages/common/common_page.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// HarmonyOS 7 Home Page for route `'/home'` (and embedded inside
/// `HarmonyMainShell`), ported from `HomeView.ets` & `GlassHeaderBar.ets` in
/// `biliharmony@5a045bc`.
///
/// Reuses PiliPlus's real [HomeController] and upstream `TabBarView` child
/// pages (`controller.tabs`), replacing the default AppBar + Material TabBar
/// with:
/// - Progressive top blur + protective top mist (`HarmonyHeaderBackdrop`)
/// - Floating [HarmonyLiquidGlassHeader] with handedness-aware avatar &
///   frosted search capsule
/// - Floating pill sub-tabs capsule (`_HarmonyHomeSubTabsBar`) with continuous
///   swipe-tracked sliding accent indicator and [HarmonyHeaderMessageButton]
class HarmonyHomePage extends StatefulWidget {
  const HarmonyHomePage({
    super.key,
    this.homeController,
    this.mainController,
    this.sinkProgress,
  });

  /// Optional injected [HomeController] (defaults to `Get.putOrFind`).
  final HomeController? homeController;

  /// Optional injected [MainController] (defaults to `Get.putOrFind`).
  final MainController? mainController;

  /// Optional sink progress listenable (defaults to
  /// [HarmonySinkProgress.instance]).
  final ValueListenable<double>? sinkProgress;

  @override
  State<HarmonyHomePage> createState() => _HarmonyHomePageState();
}

class _HarmonyHomePageState extends CommonPageState<HarmonyHomePage>
    with AutomaticKeepAliveClientMixin {
  late final HarmonyHomeAdapter _homeAdapter;
  late final HarmonyMainAdapter _mainAdapter;
  late final HarmonyHeaderFadeController _headerFade;
  late final ValueNotifier<double> _feedScrollOffset;
  StreamSubscription<String>? _searchHintSub;
  int _lastTabIndex = 0;

  ValueListenable<double> get _sinkListenable =>
      widget.sinkProgress ?? HarmonySinkProgress.instance;

  @override
  bool get wantKeepAlive => true;

  @override
  bool get needsCorrection => false;

  @override
  void initState() {
    super.initState();
    _homeAdapter = HarmonyHomeAdapter(controller: widget.homeController);
    _mainAdapter = HarmonyMainAdapter(controller: widget.mainController);
    _headerFade = HarmonyHeaderFadeController();
    _feedScrollOffset = ValueNotifier<double>(0.0);
    _lastTabIndex = _homeAdapter.tabController.index;
    _homeAdapter.tabController.addListener(_onTabControllerChanged);
    _homeAdapter.tabController.animation?.addListener(_onTabAnimationTick);
    _headerFade.addListener(_syncNativeHomeChrome);
    HarmonyNativeChrome.instance.enabled.addListener(_syncNativeHomeChrome);
    _searchHintSub = _homeAdapter.defaultSearch.listen(
      (_) => _syncNativeHomeChrome(),
    );
    HarmonyNativeChrome.instance.bindHomeCallbacks(
      onSearchTap: _homeAdapter.openSearch,
      onSubTabTap: _homeAdapter.onTabTap,
    );
  }

  void _onTabAnimationTick() {
    if (!HarmonyNativeChrome.instance.enabled.value) return;
    final pos =
        _homeAdapter.tabController.animation?.value ??
        _homeAdapter.tabController.index.toDouble();
    HarmonyNativeChrome.instance.updateHomeState(homeTabPosition: pos);
  }

  void _syncNativeHomeChrome() {
    if (!mounted || !HarmonyNativeChrome.instance.enabled.value) {
      return;
    }
    final showHeader =
        !_mainAdapter.useSideBar && MediaQuery.isPortraitOf(context);
    final tabs = _homeAdapter.tabs;
    final tabController = _homeAdapter.tabController;
    final tabPos =
        tabController.animation?.value ?? tabController.index.toDouble();
    HarmonyNativeChrome.instance.updateHomeState(
      showHeader: showHeader,
      hasSubTabs: tabs.length > 1,
      headerFade: showHeader ? _headerFade.value : 0.0,
      searchHint: _homeAdapter.resolvedSearchHint,
      homeTabs: tabs.map((HomeTabType t) => t.label).toList(growable: false),
      homeTabIndex: tabController.index,
      homeTabPosition: tabPos,
    );
  }

  void _onTabControllerChanged() {
    final currentIndex = _homeAdapter.tabController.index;
    if (currentIndex != _lastTabIndex) {
      _lastTabIndex = currentIndex;
      _headerFade.reset();
      if (_feedScrollOffset.value != 0.0) {
        _feedScrollOffset.value = 0.0;
      }
    }
    _syncNativeHomeChrome();
  }

  @override
  void dispose() {
    _searchHintSub?.cancel();
    _searchHintSub = null;
    HarmonyNativeChrome.instance.enabled.removeListener(_syncNativeHomeChrome);
    _headerFade.removeListener(_syncNativeHomeChrome);
    _homeAdapter.tabController.animation?.removeListener(_onTabAnimationTick);
    _homeAdapter.tabController.removeListener(_onTabControllerChanged);
    HarmonyNativeChrome.instance.unbindHomeCallbacks(
      onSearchTap: _homeAdapter.openSearch,
      onSubTabTap: _homeAdapter.onTabTap,
    );
    _headerFade.dispose();
    _feedScrollOffset.dispose();
    super.dispose();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final pixels = notification.metrics.pixels.isFinite
        ? notification.metrics.pixels.clamp(0.0, 240.0)
        : 0.0;
    if ((_feedScrollOffset.value - pixels).abs() > 0.5 ||
        (pixels == 0.0 && _feedScrollOffset.value != 0.0)) {
      _feedScrollOffset.value = pixels;
    }
    if (notification is ScrollUpdateNotification) {
      if (notification.metrics.pixels <= 0.5) {
        _headerFade.reset();
        return false;
      }
      final delta = notification.scrollDelta;
      if (delta != null && delta != 0.0) {
        _headerFade.updateByDelta(delta);
      }
    } else if (notification is OverscrollNotification) {
      if (notification.overscroll < 0.0) {
        _headerFade.reset();
      }
    }
    return false;
  }

  Widget _buildHeaderAvatar(bool isDark) {
    final accent = Theme.of(context).colorScheme.primary;
    const avatarSize = HarmonyLayoutTokens.headerClearBarHeight;
    return Obx(() {
      final loggedIn = _mainAdapter.isLogin.value;
      final face = _mainAdapter.userFace.value;
      final incognito = _mainAdapter.isAnonymous.value;

      final Widget baseAvatar = loggedIn && face.isNotEmpty
          ? NetworkImgLayer(
              type: ImageType.avatar,
              width: avatarSize,
              height: avatarSize,
              src: face,
            )
          : ColoredBox(
              color: HarmonySurfaceTokens.insetBg(isDark),
              child: Icon(
                Icons.person_rounded,
                size: avatarSize * 0.52,
                color: loggedIn
                    ? HarmonyTypographyTokens.metadata(isDark)
                    : accent,
              ),
            );

      if (!loggedIn || !incognito) {
        return baseAvatar;
      }
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          baseAvatar,
          Align(
            alignment: Alignment.bottomRight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: HarmonySurfaceTokens.elevatedBg(isDark),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2.0),
                child: Icon(
                  MdiIcons.incognito,
                  size: 12.0,
                  color: HarmonyTypographyTokens.primary(isDark),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final showHeader =
        !_mainAdapter.useSideBar && MediaQuery.isPortraitOf(context);
    final hasSubTabs = _homeAdapter.tabs.length > 1;
    _syncNativeHomeChrome();

    // Expanded top clearance keeps the first row of upstream video cards and
    // pull-to-refresh spinners completely unobstructed at scroll position 0,
    // while collapsing cleanly all the way to y = 0 once scrolled so colorful
    // covers glide directly behind the top progressive blur & glass capsules
    // (including when the search capsule re-expands mid-feed on upward scroll).
    final expandedContentTop = showHeader
        ? topInset + (hasSubTabs ? 100.0 : 58.0)
        : (hasSubTabs ? 50.0 : 6.0);

    final feedBody = onBuild(
      NotificationListener<ScrollNotification>(
        onNotification: _handleScrollNotification,
        child: tabBarView(
          controller: _homeAdapter.tabController,
          children: _homeAdapter.tabs
              .map((HomeTabType tab) => tab.page)
              .toList(growable: false),
        ),
      ),
    );

    return ColoredBox(
      color: HarmonySurfaceTokens.pageBg(isDark),
      child: ValueListenableBuilder<bool>(
        valueListenable: HarmonyNativeChrome.instance.enabled,
        builder: (BuildContext _, bool nativeChromeOn, Widget? _) {
          return ValueListenableBuilder<bool>(
            valueListenable: HarmonyPlatform.glassEnabled,
            builder: (BuildContext ctx, bool glassOn, Widget? _) {
              return Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  // 1. Upstream TabBarView feed (all PiliPlus tabs, filters & PTR)
                  ValueListenableBuilder<double>(
                    valueListenable: _feedScrollOffset,
                    builder:
                        (BuildContext _, double scrollOffset, Widget? child) {
                          final currentTop = showHeader
                              ? (expandedContentTop - scrollOffset).clamp(
                                  0.0,
                                  expandedContentTop,
                                )
                              : expandedContentTop;
                          return Padding(
                            padding: EdgeInsets.only(top: currentTop),
                            child: child,
                          );
                        },
                    child: feedBody,
                  ),

                  // 2. Progressive top blur + protective mist overlay (Flutter fallback
                  // when native ArkUI HDS chrome is inactive)
                  if (!nativeChromeOn && (showHeader || hasSubTabs))
                    Positioned(
                      left: 0.0,
                      right: 0.0,
                      top: 0.0,
                      child: ValueListenableBuilder<double>(
                        valueListenable: _headerFade,
                        builder: (BuildContext _, double fade, Widget? _) {
                          final effectiveFade = showHeader
                              ? fade.clamp(0.0, 1.0)
                              : 0.0;
                          return _HarmonyProgressiveTopBackdrop(
                            statusBarInset: showHeader ? topInset : 0.0,
                            withChannels: hasSubTabs,
                            fade: effectiveFade,
                            glassEnabled: glassOn,
                          );
                        },
                      ),
                    ),

                  // 3. Top liquid-glass header (Flutter fallback)
                  if (!nativeChromeOn && showHeader)
                    Positioned(
                      left: 0.0,
                      right: 0.0,
                      top: 0.0,
                      child: AnimatedBuilder(
                        animation: Listenable.merge(<Listenable>[
                          _headerFade,
                          HarmonyHandedness.isLeftHanded,
                          _sinkListenable,
                        ]),
                        builder: (BuildContext _, Widget? _) {
                          final sink = _sinkListenable.value.clamp(0.0, 1.0);
                          final headerOpacity =
                              (1.0 -
                                      sink *
                                          HarmonyMotionTokens
                                              .sinkHeaderOpacityDelta)
                                  .clamp(0.0, 1.0);
                          return Opacity(
                            opacity: headerOpacity,
                            child: Obx(
                              () => HarmonyLiquidGlassHeader(
                                searchHint: _homeAdapter.resolvedSearchHint,
                                avatar: _buildHeaderAvatar(isDark),
                                isLeftHanded:
                                    HarmonyHandedness.isLeftHanded.value,
                                clearSurface: true,
                                backdropInContent: true,
                                fade: _headerFade.value,
                                glassEnabled: glassOn,
                                onSearchTap: _homeAdapter.openSearch,
                                onAvatarTap: _mainAdapter.toMinePage,
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                  // 4. Floating pill sub-tabs bar + glass message button (Flutter fallback)
                  if (!nativeChromeOn && (hasSubTabs || showHeader))
                    Positioned(
                      left: 0.0,
                      right: 0.0,
                      top: 0.0,
                      child: AnimatedBuilder(
                        animation: Listenable.merge(<Listenable>[
                          _headerFade,
                          HarmonyHandedness.isLeftHanded,
                          _sinkListenable,
                        ]),
                        builder: (BuildContext _, Widget? _) {
                          final sink = _sinkListenable.value.clamp(0.0, 1.0);
                          final subBarOpacity =
                              (1.0 -
                                      sink *
                                          HarmonyMotionTokens
                                              .sinkHeaderOpacityDelta)
                                  .clamp(0.0, 1.0);
                          return Opacity(
                            opacity: subBarOpacity,
                            child: _HarmonyFloatingSubTabsBar(
                              homeAdapter: _homeAdapter,
                              mainAdapter: _mainAdapter,
                              statusBarInset: showHeader ? topInset : 0.0,
                              showHeader: showHeader,
                              fade: showHeader ? _headerFade.value : 0.0,
                              isLeftHanded:
                                  HarmonyHandedness.isLeftHanded.value,
                              glassEnabled: glassOn,
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Multi-band progressive top blur + [HarmonyHeaderBackdrop] mist ported from
/// `topProgressiveBlurOptions` (`ImmersiveSurfaces.ets`) + `HeaderBackdrop`
/// (`GlassHeaderBar.ets`).
class _HarmonyProgressiveTopBackdrop extends StatelessWidget {
  const _HarmonyProgressiveTopBackdrop({
    required this.statusBarInset,
    required this.withChannels,
    required this.fade,
    required this.glassEnabled,
  });

  final double statusBarInset;
  final bool withChannels;
  final double fade;
  final bool glassEnabled;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final clampedFade = fade.clamp(0.0, 1.0);
    final fullHeight = statusBarInset + (withChannels ? 104.0 : 72.0);
    final collapseOffset = (withChannels ? 47.0 : 26.0) * clampedFade;
    final visibleHeight = (fullHeight - collapseOffset).clamp(0.0, fullHeight);

    return IgnorePointer(
      child: Stack(
        alignment: Alignment.topCenter,
        children: <Widget>[
          if (glassEnabled && visibleHeight > 0.0)
            SizedBox(
              width: double.infinity,
              height: visibleHeight,
              child: Column(
                children: <Widget>[
                  _BlurBand(
                    flex: 46,
                    sigma: 18.0,
                    tint: isDark
                        ? const Color(0x360B0E14)
                        : const Color(0x36F6F8FC),
                  ),
                  _BlurBand(
                    flex: 32,
                    sigma: 9.0,
                    tint: isDark
                        ? const Color(0x1C0B0E14)
                        : const Color(0x1CF6F8FC),
                  ),
                  _BlurBand(
                    flex: 22,
                    sigma: 3.5,
                    tint: isDark
                        ? const Color(0x0A0B0E14)
                        : const Color(0x0AF6F8FC),
                  ),
                ],
              ),
            ),
          HarmonyHeaderBackdrop(
            statusBarInset: statusBarInset,
            withChannels: withChannels,
            clearSurface: true,
            fade: clampedFade,
            glassEnabled: glassEnabled,
          ),
        ],
      ),
    );
  }
}

class _BlurBand extends StatelessWidget {
  const _BlurBand({
    required this.flex,
    required this.sigma,
    required this.tint,
  });

  final int flex;
  final double sigma;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: ColoredBox(color: tint, child: const SizedBox.expand()),
        ),
      ),
    );
  }
}

/// Floating pill sub-tabs row ported from `FloatingSubTabs` + `HomeView.SubTabs`
/// in `biliharmony@5a045bc`.
///
/// Slides upward into the header row as the search capsule collapses and
/// automatically indents `52vp` on the persistent avatar's side according to
/// [isLeftHanded], keeping the circular avatar completely unobstructed.
class _HarmonyFloatingSubTabsBar extends StatefulWidget {
  const _HarmonyFloatingSubTabsBar({
    required this.homeAdapter,
    required this.mainAdapter,
    required this.statusBarInset,
    required this.showHeader,
    required this.fade,
    required this.isLeftHanded,
    required this.glassEnabled,
  });

  final HarmonyHomeAdapter homeAdapter;
  final HarmonyMainAdapter mainAdapter;
  final double statusBarInset;
  final bool showHeader;
  final double fade;
  final bool isLeftHanded;
  final bool glassEnabled;

  @override
  State<_HarmonyFloatingSubTabsBar> createState() =>
      _HarmonyFloatingSubTabsBarState();
}

class _HarmonyFloatingSubTabsBarState
    extends State<_HarmonyFloatingSubTabsBar> {
  final ScrollController _tabsScrollController = ScrollController();
  late List<GlobalKey> _tabKeys;
  int _lastCenteredIndex = -1;

  @override
  void initState() {
    super.initState();
    _tabKeys = List<GlobalKey>.generate(
      widget.homeAdapter.tabs.length,
      (_) => GlobalKey(),
    );
    _lastCenteredIndex = widget.homeAdapter.tabController.index;
    widget.homeAdapter.tabController.addListener(_handleTabIndexChange);
  }

  @override
  void didUpdateWidget(covariant _HarmonyFloatingSubTabsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.homeAdapter.tabController !=
        widget.homeAdapter.tabController) {
      oldWidget.homeAdapter.tabController.removeListener(_handleTabIndexChange);
      widget.homeAdapter.tabController.addListener(_handleTabIndexChange);
    }
    if (_tabKeys.length != widget.homeAdapter.tabs.length) {
      _tabKeys = List<GlobalKey>.generate(
        widget.homeAdapter.tabs.length,
        (_) => GlobalKey(),
      );
    }
  }

  void _handleTabIndexChange() {
    final index = widget.homeAdapter.tabController.index;
    if (index == _lastCenteredIndex) {
      return;
    }
    _lastCenteredIndex = index;
    _scrollActiveTabIntoView(index);
  }

  void _scrollActiveTabIntoView(int index) {
    if (index < 0 || index >= _tabKeys.length) {
      return;
    }
    final tabContext = _tabKeys[index].currentContext;
    if (tabContext == null) {
      return;
    }
    Scrollable.ensureVisible(
      tabContext,
      alignment: 0.5,
      duration: HarmonyMotionTokens.duration(
        HarmonyMotionTokens.content,
        reduced: HarmonyMotionTokens.isReduced(context),
      ),
      curve: HarmonyMotionTokens.frictionCurve,
    );
  }

  @override
  void dispose() {
    widget.homeAdapter.tabController.removeListener(_handleTabIndexChange);
    _tabsScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final reduced = HarmonyMotionTokens.isReduced(context);
    final clampedFade = widget.fade.clamp(0.0, 1.0);
    final tabs = widget.homeAdapter.tabs;
    final hasSubTabs = tabs.length > 1;
    final topMargin = widget.showHeader
        ? widget.statusBarInset + 11.0 + 47.0 * (1.0 - clampedFade)
        : widget.statusBarInset + 8.0;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: widget.isLeftHanded ? 1.0 : 0.0),
      duration: HarmonyMotionTokens.duration(
        const Duration(milliseconds: 320),
        reduced: reduced,
      ),
      curve: Curves.easeInOut,
      builder: (BuildContext _, double handPosition, Widget? child) {
        final avatarClearance = widget.showHeader ? 52.0 * clampedFade : 0.0;
        final leftPadding = 16.0 + avatarClearance * (1.0 - handPosition);
        final rightPadding = 16.0 + avatarClearance * handPosition;
        return Padding(
          padding: EdgeInsets.only(
            left: leftPadding,
            right: rightPadding,
            top: topMargin,
          ),
          child: child,
        );
      },
      child: SizedBox(
        height: 36.0,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (hasSubTabs)
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: HarmonyGlassCapsule(
                    height: 36.0,
                    clearSurface: true,
                    glassEnabled: widget.glassEnabled,
                    padding: const EdgeInsets.symmetric(horizontal: 3.0),
                    child: AnimatedBuilder(
                      animation:
                          widget.homeAdapter.tabController.animation ??
                          widget.homeAdapter.tabController,
                      builder: (BuildContext _, Widget? _) {
                        final tabController = widget.homeAdapter.tabController;
                        final tabPosition =
                            tabController.animation?.value ??
                            tabController.index.toDouble();
                        final visualIndex = tabPosition.round().clamp(
                          0,
                          tabs.length - 1,
                        );
                        return ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (Rect bounds) {
                            return const LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: <Color>[
                                Color(0xFFFFFFFF),
                                Color(0xFFFFFFFF),
                                Color(0x00FFFFFF),
                              ],
                              stops: <double>[0.0, 0.88, 1.0],
                            ).createShader(bounds);
                          },
                          child: SingleChildScrollView(
                            controller: _tabsScrollController,
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.only(right: 12.0),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: <Widget>[
                                for (
                                  int i = 0;
                                  i < tabs.length;
                                  i++
                                ) ...<Widget>[
                                  if (i > 0) const SizedBox(width: 2.0),
                                  _HarmonySubTabPill(
                                    key: _tabKeys[i],
                                    label: tabs[i].label,
                                    selected: visualIndex == i,
                                    emphasis: (1.0 - (tabPosition - i).abs())
                                        .clamp(0.0, 1.0),
                                    isDark: isDark,
                                    accent: accent,
                                    reduced: reduced,
                                    onTap: () => widget.homeAdapter.onTabTap(i),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            if (widget.showHeader) ...<Widget>[
              if (hasSubTabs) const SizedBox(width: 8.0) else const Spacer(),
              Obx(
                () => HarmonyHeaderMessageButton(
                  unreadCount: widget.mainAdapter.unreadMessageCount,
                  buttonSize: 36.0,
                  accentColor: accent,
                  glassEnabled: widget.glassEnabled,
                  onTap: widget.mainAdapter.openMessages,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Individual sub-tab pill inside `_HarmonyFloatingSubTabsBar`, matching
/// `HomeView.SubTabItem` + `SlidingTabIndicator` in `biliharmony@5a045bc`.
class _HarmonySubTabPill extends StatelessWidget {
  const _HarmonySubTabPill({
    super.key,
    required this.label,
    required this.selected,
    required this.emphasis,
    required this.isDark,
    required this.accent,
    required this.reduced,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final double emphasis;
  final bool isDark;
  final Color accent;
  final bool reduced;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textScale = reduced ? 1.0 : (1.0 + 0.03 * emphasis);
    final labelColor = selected
        ? HarmonyTypographyTokens.primary(isDark)
        : HarmonyTypographyTokens.secondary(isDark);
    final indicatorWidth = 16.0 * emphasis;

    return HarmonyPressable(
      onTap: onTap,
      pressedScale: 0.93,
      pressedOpacity: 0.80,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: HarmonyMotionTokens.duration(
          HarmonyMotionTokens.feedback,
          reduced: reduced,
        ),
        curve: HarmonyMotionTokens.pressCurve(reduced: reduced),
        height: 30.0,
        constraints: const BoxConstraints(minWidth: 56.0),
        padding: const EdgeInsets.symmetric(horizontal: 11.0),
        decoration: BoxDecoration(
          color: selected
              ? HarmonySurfaceTokens.accentTint(accent, isDark)
              : Colors.transparent,
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusPill),
          ),
          border: selected
              ? Border.all(
                  width: 0.6,
                  color: HarmonySurfaceTokens.accentBorder(accent, isDark),
                )
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Transform.scale(
              scale: textScale,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: labelColor,
                ),
              ),
            ),
            const SizedBox(height: 2.0),
            SizedBox(
              height: 2.5,
              width: 16.0,
              child: Center(
                child: Opacity(
                  opacity: emphasis,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(1.25),
                      ),
                      boxShadow: emphasis > 0.25
                          ? <BoxShadow>[
                              BoxShadow(
                                blurRadius: 4.0,
                                color: HarmonyColorUtil.withByteAlpha(
                                  accent,
                                  isDark ? 0x66 : 0x4D,
                                ),
                              ),
                            ]
                          : const <BoxShadow>[],
                    ),
                    child: SizedBox(width: indicatorWidth, height: 2.5),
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
