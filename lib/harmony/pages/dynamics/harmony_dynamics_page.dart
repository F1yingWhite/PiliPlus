import 'dart:ui' show ImageFilter;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/harmony/adapters/harmony_dynamics_adapter.dart';
import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/pages/dynamics/harmony_dynamic_up_sidebar.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/harmony/widgets/harmony_liquid_glass_header.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/pages/dynamics_tab/view.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide DraggableScrollableSheet;

/// HarmonyOS 7 Dynamics page override for route `'/dynamics'`.
///
/// Faithfully ports `DynamicView.ets`, `DynamicUpSidebar.ets`, and
/// `FloatingDynTypeFilter.ets` (`5a045bc`) while reusing 100% of upstream
/// PiliPlus's `DynamicsController` and `DynamicsTabPage` feed cards, voting,
/// forwarding, publishing, and API logic.
class HarmonyDynamicsPage extends StatefulWidget {
  const HarmonyDynamicsPage({super.key, this.topInset});

  /// Optional explicit top safe-area inset override. Defaults to
  /// `MediaQuery.paddingOf(context).top` so it adapts cleanly both inside
  /// edge-to-edge HarmonyOS shells and containers that already applied
  /// `SafeArea`.
  final double? topInset;

  @override
  State<HarmonyDynamicsPage> createState() => _HarmonyDynamicsPageState();
}

class _HarmonyDynamicsPageState extends State<HarmonyDynamicsPage>
    with AutomaticKeepAliveClientMixin {
  late final HarmonyDynamicsAdapter _adapter;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  /// Reactive scroll-collapse progress (`0.0` at top -> `1.0` scrolled down).
  /// Scoped to a [ValueNotifier] so scrolling only repaints the floating
  /// header & filter capsule without rebuilding dynamic feed cards.
  final ValueNotifier<double> _headerFade = ValueNotifier<double>(0.0);

  static const double _topRowHeight = 40.0;
  static const double _filterHeight = 36.0;
  static const double _headerExpandedExtent = 96.0;
  static const double _fadeScrollRange = 96.0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _adapter = HarmonyDynamicsAdapter();
    _adapter.tabController.addListener(_onTabChanged);
  }

  @override
  void dispose() {
    _adapter.tabController.removeListener(_onTabChanged);
    _headerFade.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (!mounted) return;
    if (_headerFade.value != 0.0) {
      _headerFade.value = 0.0;
    }
    setState(() {});
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.horizontal) {
      return false;
    }

    // Update immersive header fade smoothly from vertical feed scroll position.
    if (notification is ScrollUpdateNotification ||
        notification is ScrollEndNotification) {
      final pixels = notification.metrics.pixels;
      final nextFade = clampDouble(pixels / _fadeScrollRange, 0.0, 1.0);
      if ((nextFade - _headerFade.value).abs() > 0.005) {
        _headerFade.value = nextFade;
      }
    }

    // Forward scroll notifications to PiliPlus's MainController bar-hide logic
    // (mirrors CommonPageState without crashing when MainController is absent).
    if (_adapter.shouldIgnoreMainScrollCheck || !_adapter.useMainBottomNav) {
      return false;
    }

    final barOffset = _adapter.mainBarOffset;
    if (barOffset != null) {
      if (notification is ScrollUpdateNotification) {
        if (notification.dragDetails == null) return false;
        final pixel = notification.metrics.pixels;
        final delta = notification.scrollDelta ?? 0.0;
        if (pixel < 0.0 && delta > 0.0) return false;
        barOffset.value = clampDouble(
          barOffset.value + delta,
          0.0,
          Style.topBarHeight,
        );
      } else if (notification is OverscrollNotification) {
        barOffset.value = clampDouble(
          barOffset.value + notification.overscroll,
          0.0,
          Style.topBarHeight,
        );
      }
      return false;
    }

    if (notification is UserScrollNotification) {
      switch (notification.direction) {
        case ScrollDirection.forward:
          _adapter.homeShowTopBar?.value = true;
          _adapter.mainShowBottomBar?.value = true;
        case ScrollDirection.reverse:
          _adapter.homeShowTopBar?.value = false;
          _adapter.mainShowBottomBar?.value = false;
        case ScrollDirection.idle:
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final topInset = widget.topInset ?? MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final position = _adapter.upPanelPosition;

    final Widget feedTabs = NotificationListener<ScrollNotification>(
      onNotification: _handleScrollNotification,
      child: tabBarView(
        controller: _adapter.tabController,
        children: DynamicsTabType.values
            .map((DynamicsTabType e) => DynamicsTabPage(dynamicsType: e))
            .toList(growable: false),
      ),
    );

    final double headerClearance = topInset + _headerExpandedExtent;
    final double railBottomInset = bottomInset + 96.0;

    Widget? drawer;
    Widget? endDrawer;
    Widget bodyContent;

    switch (position) {
      case UpPanelPosition.top:
        bodyContent = Padding(
          padding: EdgeInsets.only(top: headerClearance),
          child: Column(
            children: <Widget>[
              HarmonyDynamicUpSidebar(
                adapter: _adapter,
                edge: HarmonyUpSidebarEdge.top,
                bottomInset: 0.0,
                onSelectionChanged: () {
                  if (mounted) setState(() {});
                },
              ),
              Expanded(child: feedTabs),
            ],
          ),
        );
      case UpPanelPosition.leftFixed:
        bodyContent = Row(
          children: <Widget>[
            HarmonyDynamicUpSidebar(
              adapter: _adapter,
              edge: HarmonyUpSidebarEdge.left,
              topInset: headerClearance,
              bottomInset: railBottomInset,
              onSelectionChanged: () {
                if (mounted) setState(() {});
              },
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: headerClearance),
                child: feedTabs,
              ),
            ),
          ],
        );
      case UpPanelPosition.rightFixed:
        bodyContent = Row(
          children: <Widget>[
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: headerClearance),
                child: feedTabs,
              ),
            ),
            HarmonyDynamicUpSidebar(
              adapter: _adapter,
              edge: HarmonyUpSidebarEdge.right,
              topInset: headerClearance,
              bottomInset: railBottomInset,
              onSelectionChanged: () {
                if (mounted) setState(() {});
              },
            ),
          ],
        );
      case UpPanelPosition.leftDrawer:
        drawer = Drawer(
          width: HarmonyDynamicUpSidebar.railWidth + 6.0,
          backgroundColor: Colors.transparent,
          elevation: 0.0,
          child: HarmonyDynamicUpSidebar(
            adapter: _adapter,
            edge: HarmonyUpSidebarEdge.left,
            topInset: topInset + 12.0,
            bottomInset: railBottomInset,
            onSelectionChanged: () {
              _scaffoldKey.currentState?.closeDrawer();
              if (mounted) setState(() {});
            },
          ),
        );
        bodyContent = Padding(
          padding: EdgeInsets.only(top: headerClearance),
          child: feedTabs,
        );
      case UpPanelPosition.rightDrawer:
        endDrawer = Drawer(
          width: HarmonyDynamicUpSidebar.railWidth + 6.0,
          backgroundColor: Colors.transparent,
          elevation: 0.0,
          child: HarmonyDynamicUpSidebar(
            adapter: _adapter,
            edge: HarmonyUpSidebarEdge.right,
            topInset: topInset + 12.0,
            bottomInset: railBottomInset,
            onSelectionChanged: () {
              _scaffoldKey.currentState?.closeEndDrawer();
              if (mounted) setState(() {});
            },
          ),
        );
        bodyContent = Padding(
          padding: EdgeInsets.only(top: headerClearance),
          child: feedTabs,
        );
    }

    return Scaffold(
      key: _scaffoldKey,
      primary: false,
      resizeToAvoidBottomInset: false,
      backgroundColor: HarmonySurfaceTokens.pageBg(isDark),
      drawer: drawer,
      endDrawer: endDrawer,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          bodyContent,
          // Progressive top blur + protective mist backdrop + floating glass header
          Positioned(
            top: 0.0,
            left: 0.0,
            right: 0.0,
            child: ValueListenableBuilder<double>(
              valueListenable: _headerFade,
              builder: (BuildContext ctx, double fade, Widget? _) {
                return _HarmonyDynamicsImmersiveTopChrome(
                  adapter: _adapter,
                  topInset: topInset,
                  fade: fade,
                  isDark: isDark,
                  accent: accent,
                  position: position,
                  onOpenDrawer: position == UpPanelPosition.leftDrawer
                      ? () => _scaffoldKey.currentState?.openDrawer()
                      : (position == UpPanelPosition.rightDrawer
                            ? () => _scaffoldKey.currentState?.openEndDrawer()
                            : null),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Top liquid-glass header + progressive top blur + floating `FloatingDynTypeFilter`
/// capsule ported from `DynamicView.ets` & `FloatingDynTypeFilter.ets`.
class _HarmonyDynamicsImmersiveTopChrome extends StatelessWidget {
  const _HarmonyDynamicsImmersiveTopChrome({
    required this.adapter,
    required this.topInset,
    required this.fade,
    required this.isDark,
    required this.accent,
    required this.position,
    this.onOpenDrawer,
  });

  final HarmonyDynamicsAdapter adapter;
  final double topInset;
  final double fade;
  final bool isDark;
  final Color accent;
  final UpPanelPosition position;
  final VoidCallback? onOpenDrawer;

  @override
  Widget build(BuildContext context) {
    final glassOn = HarmonyPlatform.glassEnabled.value;
    final clampedFade = fade.clamp(0.0, 1.0);
    final headerRowOpacity = (1.0 - (clampedFade / 0.65).clamp(0.0, 1.0)).clamp(
      0.0,
      1.0,
    );
    final totalHeight =
        topInset + _HarmonyDynamicsPageState._headerExpandedExtent;
    final filterTop = topInset + 10.0 + 44.0 * (1.0 - clampedFade);

    return SizedBox(
      width: double.infinity,
      height: totalHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          // Progressive top blur + protective mist
          _ProgressiveTopBlurStrip(
            height: topInset + 88.0 - 32.0 * clampedFade,
            isDark: isDark,
            glassOn: glassOn,
          ),
          Positioned(
            top: 0.0,
            left: 0.0,
            right: 0.0,
            child: HarmonyHeaderBackdrop(
              statusBarInset: topInset,
              withChannels: true,
              clearSurface: true,
              fade: clampedFade,
              glassEnabled: glassOn,
            ),
          ),

          // Row 1: Search glass capsule + Publish glass capsule + Message bell
          Positioned(
            top: topInset + 6.0 - 44.0 * clampedFade,
            left: 14.0,
            right: 14.0,
            height: _HarmonyDynamicsPageState._topRowHeight,
            child: IgnorePointer(
              ignoring: clampedFade >= 0.65,
              child: Opacity(
                opacity: headerRowOpacity,
                child: Row(
                  children: <Widget>[
                    if (position == UpPanelPosition.leftDrawer &&
                        onOpenDrawer != null) ...<Widget>[
                      _GlassActionButton(
                        icon: Icons.people_outline_rounded,
                        tooltip: '关注 UP 列表',
                        isDark: isDark,
                        glassOn: glassOn,
                        onTap: onOpenDrawer!,
                      ),
                      const SizedBox(width: 8.0),
                    ],
                    Expanded(
                      child: HarmonyPressable(
                        onTap: adapter.openSearch,
                        pressedScale: HarmonySurfaceTokens.pressScaleValue,
                        pressedOpacity: 0.88,
                        semanticLabel: '搜索动态、视频或 UP 主',
                        child: HarmonyGlassCapsule(
                          height: _HarmonyDynamicsPageState._topRowHeight,
                          clearSurface: true,
                          glassEnabled: glassOn,
                          padding: const EdgeInsets.only(
                            left: 13.0,
                            right: 14.0,
                          ),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                Icons.search_rounded,
                                size: 17.5,
                                color:
                                    (isDark
                                            ? const Color(0xFFE2E8F0)
                                            : const Color(0xFF334155))
                                        .withValues(alpha: 0.82),
                              ),
                              const SizedBox(width: 7.0),
                              Expanded(
                                child: Text(
                                  '搜动态、视频或 UP 主',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: isDark
                                        ? const Color(0xFFDCE3EE)
                                        : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                              Container(
                                width: 0.8,
                                height: 14.0,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 9.0,
                                ),
                                color: isDark
                                    ? const Color(0x3DFFFFFF)
                                    : const Color(0x2B0F172A),
                              ),
                              Text(
                                '搜索',
                                style: TextStyle(
                                  fontSize: 13.5,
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
                    const SizedBox(width: 8.0),
                    _GlassPublishCapsule(
                      accent: accent,
                      isDark: isDark,
                      glassOn: glassOn,
                      onTap: () => adapter.openCreateDynamic(context),
                    ),
                    const SizedBox(width: 8.0),
                    _ReactiveHeaderMessageCapsule(
                      adapter: adapter,
                      accent: accent,
                      glassOn: glassOn,
                    ),
                    if (position == UpPanelPosition.rightDrawer &&
                        onOpenDrawer != null) ...<Widget>[
                      const SizedBox(width: 8.0),
                      _GlassActionButton(
                        icon: Icons.people_outline_rounded,
                        tooltip: '关注 UP 列表',
                        isDark: isDark,
                        glassOn: glassOn,
                        onTap: onOpenDrawer!,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Row 2: Floating FloatingDynTypeFilter segmented glass pill
          Positioned(
            top: filterTop,
            left: 14.0,
            right: 14.0,
            height: _HarmonyDynamicsPageState._filterHeight,
            child: _FloatingDynTypeFilterPill(
              adapter: adapter,
              isDark: isDark,
              accent: accent,
              glassOn: glassOn,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressiveTopBlurStrip extends StatelessWidget {
  const _ProgressiveTopBlurStrip({
    required this.height,
    required this.isDark,
    required this.glassOn,
  });

  final double height;
  final bool isDark;
  final bool glassOn;

  @override
  Widget build(BuildContext context) {
    if (!glassOn || height <= 0.0) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: ClipRect(
          child: ShaderMask(
            shaderCallback: (Rect bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Color(0xFFFFFFFF),
                Color(0xB3FFFFFF),
                Color(0x55FFFFFF),
                Color(0x00FFFFFF),
              ],
              stops: <double>[0.0, 0.46, 0.78, 1.0],
            ).createShader(bounds),
            blendMode: BlendMode.dstIn,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16.0, sigmaY: 16.0),
              child: ColoredBox(
                color: isDark
                    ? const Color(0x220B0E14)
                    : const Color(0x24F2F4F7),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassActionButton extends StatelessWidget {
  const _GlassActionButton({
    required this.icon,
    required this.tooltip,
    required this.isDark,
    required this.glassOn,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool isDark;
  final bool glassOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HarmonyPressable(
      onTap: onTap,
      pressedScale: HarmonyMotionTokens.pressScaleIcon,
      pressedOpacity: 0.84,
      semanticLabel: tooltip,
      child: HarmonyGlassCapsule(
        height: _HarmonyDynamicsPageState._topRowHeight,
        width: _HarmonyDynamicsPageState._topRowHeight,
        clearSurface: true,
        glassEnabled: glassOn,
        child: Center(
          child: Icon(
            icon,
            size: 19.0,
            color: HarmonyTypographyTokens.primary(isDark),
          ),
        ),
      ),
    );
  }
}

class _GlassPublishCapsule extends StatelessWidget {
  const _GlassPublishCapsule({
    required this.accent,
    required this.isDark,
    required this.glassOn,
    required this.onTap,
  });

  final Color accent;
  final bool isDark;
  final bool glassOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HarmonyPressable(
      onTap: onTap,
      pressedScale: HarmonyMotionTokens.pressScaleIcon,
      pressedOpacity: 0.84,
      semanticLabel: '发布动态',
      child: HarmonyGlassCapsule(
        height: _HarmonyDynamicsPageState._topRowHeight,
        width: _HarmonyDynamicsPageState._topRowHeight,
        clearSurface: true,
        glassEnabled: glassOn,
        child: Center(
          child: Icon(Icons.edit_note_rounded, size: 21.0, color: accent),
        ),
      ),
    );
  }
}

class _ReactiveHeaderMessageCapsule extends StatelessWidget {
  const _ReactiveHeaderMessageCapsule({
    required this.adapter,
    required this.accent,
    required this.glassOn,
  });

  final HarmonyDynamicsAdapter adapter;
  final Color accent;
  final bool glassOn;

  @override
  Widget build(BuildContext context) {
    final unreadRx = adapter.unreadMsgCountRx;
    if (unreadRx == null) {
      return HarmonyHeaderMessageButton(
        unreadCount: 0,
        buttonSize: _HarmonyDynamicsPageState._topRowHeight,
        accentColor: accent,
        glassEnabled: glassOn,
        onTap: adapter.openMessages,
      );
    }
    return Obx(() {
      // Subscribe to unreadMsgCountRx so badge updates live.
      final _ = unreadRx.value;
      return HarmonyHeaderMessageButton(
        unreadCount: adapter.unreadMsgCount,
        buttonSize: _HarmonyDynamicsPageState._topRowHeight,
        accentColor: accent,
        glassEnabled: glassOn,
        onTap: adapter.openMessages,
      );
    });
  }
}

/// Floating segmented glass pill ported from `FloatingDynTypeFilter.ets` and
/// `DynTypeFilter` in `DynamicView.ets`.
///
/// Tracks `tabController.animation` continuously for smooth sliding accent
/// capsule motion across `全部 / 视频 / 番剧 / 专栏`, and shows an inline
/// dismissible UP pill when filtering a single UP (`DynamicsTabType.up`).
class _FloatingDynTypeFilterPill extends StatelessWidget {
  const _FloatingDynTypeFilterPill({
    required this.adapter,
    required this.isDark,
    required this.accent,
    required this.glassOn,
  });

  final HarmonyDynamicsAdapter adapter;
  final bool isDark;
  final Color accent;
  final bool glassOn;

  @override
  Widget build(BuildContext context) {
    const tabs = HarmonyDynamicsAdapter.primaryFilterTabs;
    final tabController = adapter.tabController;
    final listenable = tabController.animation ?? tabController;

    return AnimatedBuilder(
      animation: listenable,
      builder: (BuildContext ctx, Widget? _) {
        final animVal =
            tabController.animation?.value ?? tabController.index.toDouble();
        final isUpTab =
            tabController.index == DynamicsTabType.up.index &&
            adapter.currentMid > 0;
        final upName = isUpTab ? (adapter.selectedUpName ?? 'UP') : null;
        final activeChipIndex = isUpTab
            ? -1
            : animVal.round().clamp(0, tabs.length - 1);

        return Row(
          children: <Widget>[
            Expanded(
              child: HarmonyGlassCapsule(
                height: _HarmonyDynamicsPageState._filterHeight,
                clearSurface: true,
                glassEnabled: glassOn,
                child: LayoutBuilder(
                  builder: (BuildContext boxCtx, BoxConstraints constraints) {
                    final trackWidth = constraints.maxWidth;
                    final innerWidth = (trackWidth - 6.0).clamp(
                      0.0,
                      double.infinity,
                    );
                    final chipWidth = innerWidth / tabs.length;
                    final clampedPos = animVal.clamp(
                      0.0,
                      (tabs.length - 1).toDouble(),
                    );
                    final indicatorOpacity = isUpTab
                        ? 0.0
                        : (1.0 - (animVal - (tabs.length - 1)).clamp(0.0, 1.0));

                    return Stack(
                      alignment: Alignment.centerLeft,
                      children: <Widget>[
                        if (chipWidth > 4.0 && indicatorOpacity > 0.01)
                          Positioned(
                            left: 3.0 + clampedPos * chipWidth,
                            top: 3.0,
                            width: chipWidth,
                            height: 30.0,
                            child: IgnorePointer(
                              child: Opacity(
                                opacity: indicatorOpacity,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: HarmonySurfaceTokens.accentTint(
                                      accent,
                                      isDark,
                                    ),
                                    borderRadius: const BorderRadius.all(
                                      Radius.circular(15.0),
                                    ),
                                    border: Border.all(
                                      color: HarmonySurfaceTokens.accentBorder(
                                        accent,
                                        isDark,
                                      ),
                                      width: 0.7,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3.0),
                          child: Row(
                            children: <Widget>[
                              for (int i = 0; i < tabs.length; i++)
                                Expanded(
                                  child: HarmonyPressable(
                                    onTap: () => adapter.selectFilterTab(i),
                                    pressedScale:
                                        HarmonyMotionTokens.pressScaleButton,
                                    pressedOpacity: 0.72,
                                    semanticLabel: adapter.filterTabLabel(
                                      tabs[i],
                                    ),
                                    child: SizedBox(
                                      height: 30.0,
                                      child: Center(
                                        child: Text(
                                          adapter.filterTabLabel(tabs[i]),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: activeChipIndex == i
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: activeChipIndex == i
                                                ? accent
                                                : (isDark
                                                      ? const Color(0xFF9DA3AE)
                                                      : const Color(
                                                          0xFF5A6270,
                                                        )),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            if (upName != null) ...<Widget>[
              const SizedBox(width: 8.0),
              HarmonyPressable(
                onTap: () => adapter.selectUpMid(-1),
                pressedScale: HarmonyMotionTokens.pressScaleButton,
                pressedOpacity: 0.82,
                semanticLabel: '取消筛选 $upName，返回全部动态',
                child: HarmonyGlassCapsule(
                  height: _HarmonyDynamicsPageState._filterHeight,
                  clearSurface: true,
                  glassEnabled: glassOn,
                  padding: const EdgeInsets.only(left: 10.0, right: 8.0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 72.0),
                        child: Text(
                          upName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.0,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 3.0),
                      Icon(Icons.close_rounded, size: 14.0, color: accent),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
