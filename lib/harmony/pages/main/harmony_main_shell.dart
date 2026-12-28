import 'dart:async' show StreamSubscription;
import 'dart:io';

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/main_layout.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart'
    show routeObserver;
import 'package:PiliPlus/harmony/adapters/harmony_home_adapter.dart';
import 'package:PiliPlus/harmony/harmony_native_chrome.dart';
import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/pages/home/harmony_home_page.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/harmony/widgets/harmony_floating_dock.dart';
import 'package:PiliPlus/harmony/widgets/harmony_liquid_glass_header.dart';
import 'package:PiliPlus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliPlus/models/common/image_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/desktop/tray_controller.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/mobile_observer.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi;

/// HarmonyOS 7 root shell for route `'/'`, porting `Index.ets` from
/// `biliharmony@5a045bc` while reusing PiliPlus's real [MainController],
/// navigation tabs, lifecycle observers, and upstream tab pages.
///
/// Key capabilities:
/// - Delegates Home (`'/home'`) and Dynamics (`'/dynamics'`) tabs to registered
///   HarmonyOS overrides, while seamlessly embedding upstream `MinePage` (and
///   any unregistered tabs) with proper status-bar safe area padding.
/// - Overlays our signature frosted [HarmonyFloatingDock] at the bottom with
///   scroll-aware hide/show and `sinkProgress` drop+fade.
/// - Wraps the root viewport in the mirrored launcher-style background sink
///   (`1.0 -> 0.94` scale + rounded corner + theme-aware scrim) driven by
///   [HarmonySinkProgress] so video detail pushes sink the background just like
///   `biliharmony@5a045bc`.
class HarmonyMainShell extends StatefulWidget {
  const HarmonyMainShell({super.key, this.mainController, this.sinkProgress});

  /// Optional injected [MainController] (defaults to `Get.putOrFind`).
  final MainController? mainController;

  /// Optional custom sink progress listenable (defaults to
  /// [HarmonySinkProgress.instance]).
  final ValueListenable<double>? sinkProgress;

  @override
  State<HarmonyMainShell> createState() => _HarmonyMainShellState();
}

class _HarmonyMainShellState extends State<HarmonyMainShell>
    with RouteAware, WidgetsBindingObserver {
  late final HarmonyMainAdapter _adapter;
  late EdgeInsets _padding;
  late ColorScheme _colorScheme;
  Brightness? _brightness;
  GetPageRoute<dynamic>? _subscribedRoute;
  Animation<double>? _secondaryAnimation;
  bool _trackSecondarySink = false;
  bool _pushedNext = false;
  bool _modalRouteCurrent = true;
  bool _depsReady = false;
  DateTime? _lastBackPressedAt;
  final List<StreamSubscription<dynamic>> _rxSubscriptions =
      <StreamSubscription<dynamic>>[];

  ValueListenable<double> get _sinkListenable =>
      widget.sinkProgress ?? HarmonySinkProgress.instance;

  @override
  void initState() {
    super.initState();
    _adapter = HarmonyMainAdapter(controller: widget.mainController);
    addObserverMobile(this);
    if (Platform.isMacOS) {
      HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    }
    if (PlatformUtils.isDesktop) {
      WindowController.instance.init();
      TrayController.instance.init();
    }
    if (!Platform.isMacOS) {
      PiliScheme.init();
    }
    _attachNativeChromeListeners();
  }

  void _attachNativeChromeListeners() {
    HarmonyNativeChrome.instance.bindShellCallbacks(
      onDockTap: _adapter.selectTab,
      onAvatarTap: _adapter.toMinePage,
      onMessageTap: _adapter.openMessages,
      onSearchTap: _adapter.openSearch,
    );
    HarmonyNativeChrome.instance.enabled.addListener(_syncNativeChrome);
    HarmonyPlatform.glassEnabled.addListener(_syncNativeChrome);
    HarmonyHandedness.isLeftHanded.addListener(_syncNativeChrome);
    _sinkListenable.addListener(_syncNativeChrome);

    void watch(RxInterface<dynamic>? rx) {
      if (rx != null) {
        _rxSubscriptions.add(rx.listen((_) => _syncNativeChrome()));
      }
    }

    watch(_adapter.selectedIndex);
    watch(_adapter.isLogin);
    watch(_adapter.userFace);
    watch(_adapter.isAnonymous);
    watch(_adapter.msgUnReadCount);
    watch(_adapter.dynCount);
    watch(_adapter.barOffset);
    watch(_adapter.showBottomBar);
  }

  void _syncNativeChrome({bool immediate = false}) {
    if (!mounted ||
        !_depsReady ||
        !HarmonyNativeChrome.instance.enabled.value) {
      return;
    }
    final useBottomNav = _adapter.useBottomNav;
    final showDock = useBottomNav && _adapter.navigationBars.length > 1;
    double dockHideFraction = 0.0;
    if (_adapter.hideBottomBar) {
      if (_adapter.barOffset != null) {
        dockHideFraction = _adapter.syncDockHideFraction;
      } else if (_adapter.showBottomBar != null) {
        dockHideFraction = _adapter.showBottomBar!.value ? 0.0 : 1.0;
      }
    }
    final dockItems = _adapter.navigationBars
        .map(
          (NavigationBarType type) => HarmonyNativeDockItem(
            key: type.name,
            label: type.label,
            badgeCount: _adapter.badgeCountForNav(type),
          ),
        )
        .toList(growable: false);
    HarmonyNativeChrome.instance.updateShellState(
      routeCurrent: _modalRouteCurrent && !_pushedNext,
      activeShellTab: _adapter.selectedIndex.value,
      activeNavKey: _adapter.currentNav?.name ?? 'home',
      showDock: showDock,
      dockHideFraction: dockHideFraction,
      sinkProgress: _sinkListenable.value,
      isDark: _colorScheme.brightness.isDark,
      accentColor: _colorScheme.primary,
      glassEnabled: HarmonyPlatform.glassEnabled.value,
      reduceMotion: HarmonyMotionTokens.isReduced(context),
      isLeftHanded: HarmonyHandedness.isLeftHanded.value,
      avatarUrl: _adapter.userFace.value,
      isLogin: _adapter.isLogin.value,
      isAnonymous: _adapter.isAnonymous.value,
      unreadCount: _adapter.unreadMessageCount,
      dockItems: dockItems,
      statusBarInset: _padding.top,
      bottomInset: _padding.bottom,
      immediate: immediate,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _padding = MediaQuery.viewPaddingOf(context);
    _colorScheme = ColorScheme.of(context);
    _depsReady = true;
    final brightness = _colorScheme.brightness;
    NetworkImgLayer.reduce =
        NetworkImgLayer.reduceLuxColor != null && brightness.isDark;
    if (PlatformUtils.isDesktop) {
      if (_brightness != brightness) {
        _brightness = brightness;
        nativeapi.Application.instance.setBrightness(
          brightness == Brightness.dark ? .dark : .light,
        );
      }
    }
    if (!_adapter.useSideBar) {
      _adapter.isPortrait = MediaQuery.isPortraitOf(context);
    }
    _attachRouteObservers();
    final routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    final hidNow = _modalRouteCurrent && !routeCurrent;
    _modalRouteCurrent = routeCurrent;
    _syncNativeChrome(immediate: hidNow);
  }

  void _attachRouteObservers() {
    final route = ModalRoute.of(context);
    if (route is GetPageRoute<dynamic> && route != _subscribedRoute) {
      if (_subscribedRoute != null) {
        routeObserver.unsubscribe(this);
      }
      _subscribedRoute = route;
      routeObserver.subscribe(this, route);
    }

    final secondary = route?.secondaryAnimation;
    if (secondary != _secondaryAnimation) {
      _secondaryAnimation?.removeListener(_onSecondaryAnimationChanged);
      _secondaryAnimation = secondary;
      _secondaryAnimation?.addListener(_onSecondaryAnimationChanged);
    }
  }

  void _onSecondaryAnimationChanged() {
    if (widget.sinkProgress != null) {
      return;
    }
    final anim = _secondaryAnimation;
    if (anim == null) {
      return;
    }
    final raw = anim.value.clamp(0.0, 1.0);
    if (!_trackSecondarySink) {
      if (raw <= 0.001) {
        HarmonySinkProgress.instance.setRouteProgress(0.0);
      }
      return;
    }
    if (HarmonyMotionTokens.isReduced(context)) {
      HarmonySinkProgress.instance.setRouteProgress(0.0);
      return;
    }
    final curved = HarmonyMotionTokens.launcherHeroCurve
        .transform(raw)
        .clamp(0.0, 1.0);
    HarmonySinkProgress.instance.setRouteProgress(curved);
    if (anim.status == AnimationStatus.dismissed) {
      _trackSecondarySink = false;
      HarmonySinkProgress.instance.setRouteProgress(0.0);
    }
  }

  @override
  void didPopNext() {
    addObserverMobile(this);
    _pushedNext = false;
    _modalRouteCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    _adapter.onResumeOrReturn();
    if ((_secondaryAnimation?.value ?? 0.0) <= 0.001) {
      _trackSecondarySink = false;
      HarmonySinkProgress.instance.setRouteProgress(0.0);
    }
    _syncNativeChrome(immediate: true);
    super.didPopNext();
  }

  @override
  void didPushNext() {
    removeObserverMobile(this);
    _pushedNext = true;
    final pushedRoute = Get.currentRoute;
    _trackSecondarySink =
        pushedRoute == '/videoV' || pushedRoute.startsWith('/video');
    _syncNativeChrome(immediate: true);
    super.didPushNext();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _adapter.onResumeOrReturn();
    }
  }

  @override
  void dispose() {
    for (final sub in _rxSubscriptions) {
      sub.cancel();
    }
    _rxSubscriptions.clear();
    HarmonyNativeChrome.instance.enabled.removeListener(_syncNativeChrome);
    HarmonyPlatform.glassEnabled.removeListener(_syncNativeChrome);
    HarmonyHandedness.isLeftHanded.removeListener(_syncNativeChrome);
    _sinkListenable.removeListener(_syncNativeChrome);
    HarmonyNativeChrome.instance.unbindShellCallbacks(
      onDockTap: _adapter.selectTab,
      onAvatarTap: _adapter.toMinePage,
      onMessageTap: _adapter.openMessages,
      onSearchTap: _adapter.openSearch,
    );
    _secondaryAnimation?.removeListener(_onSecondaryAnimationChanged);
    _secondaryAnimation = null;
    if (_subscribedRoute != null) {
      routeObserver.unsubscribe(this);
      _subscribedRoute = null;
    }
    if (widget.sinkProgress == null) {
      HarmonySinkProgress.instance.setRouteProgress(0.0);
    }
    if (Platform.isMacOS) {
      HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    }
    if (PlatformUtils.isDesktop) {
      WindowController.instance.dispose();
      TrayController.instance.dispose();
    }
    removeObserverMobile(this);
    PiliScheme.listener?.cancel();
    GStorage.close();
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    return event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyR &&
        HardwareKeyboard.instance.isMetaPressed &&
        _adapter.refreshRecommendations();
  }

  void _exitApp() {
    if (Platform.isAndroid) {
      AndroidHelper.back();
    } else {
      SystemNavigator.pop();
    }
  }

  void _onPopInvokedWithResult(bool didPop, Object? result) {
    if (didPop) {
      return;
    }
    if (_adapter.directExitOnBack) {
      _exitApp();
      return;
    }
    if (_adapter.currentIndex != 0) {
      _lastBackPressedAt = null;
      _adapter.resetBarsOnReturnToHome();
      return;
    }
    if (Platform.isAndroid) {
      AndroidHelper.back();
      return;
    }
    final now = DateTime.now();
    final last = _lastBackPressedAt;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      _lastBackPressedAt = null;
      _exitApp();
    } else {
      _lastBackPressedAt = now;
      SmartDialog.showToast('再按一次退出应用');
    }
  }

  Widget _buildTabContent(BuildContext context, {required bool useBottomNav}) {
    final children = _adapter.navigationBars
        .map((NavigationBarType type) {
          final resolved = _adapter.resolveTabPage(
            context,
            type,
            homeFallback: (_) => HarmonyHomePage(
              mainController: _adapter.controller,
              sinkProgress: _sinkListenable,
            ),
          );
          if (!useBottomNav) {
            return resolved.page;
          }
          // HarmonyOS override pages paint edge-to-edge under the status bar
          // with progressive top blur; upstream pages (such as MinePage) rely
          // on top & horizontal safe-area padding provided by the main shell.
          if (resolved.isHarmonyOverride) {
            return resolved.page;
          }
          return Padding(
            padding: EdgeInsets.only(
              top: _padding.top,
              left: _padding.left,
              right: _padding.right,
            ),
            child: resolved.page,
          );
        })
        .toList(growable: false);

    if (_adapter.mainTabBarView) {
      return TabBarView(
        controller: _adapter.pageController as TabController,
        physics: const NeverScrollableScrollPhysics(),
        scrollDirection: useBottomNav ? Axis.horizontal : Axis.vertical,
        children: children,
      );
    }
    return PageView(
      controller: _adapter.pageController as PageController,
      physics: const NeverScrollableScrollPhysics(),
      children: children,
    );
  }

  Widget? _buildFloatingDock(double sinkProgress) {
    if (_adapter.navigationBars.length <= 1) {
      return null;
    }
    return ValueListenableBuilder<bool>(
      valueListenable: HarmonyNativeChrome.instance.enabled,
      builder: (BuildContext _, bool nativeChromeOn, Widget? _) {
        if (nativeChromeOn) {
          return const SizedBox.shrink();
        }
        return ValueListenableBuilder<bool>(
          valueListenable: HarmonyPlatform.glassEnabled,
          builder: (BuildContext ctx, bool glassOn, Widget? _) {
            final dock = Obx(
              () => HarmonyFloatingDock(
                items: _adapter.buildDockItems(),
                currentIndex: _adapter.selectedIndex.value,
                onTap: _adapter.selectTab,
                glassEnabled: glassOn,
                sinkProgress: sinkProgress,
              ),
            );

            if (_adapter.hideBottomBar) {
              final barOffset = _adapter.barOffset;
              if (barOffset != null) {
                return Obx(() {
                  final hideFraction = _adapter.syncDockHideFraction;
                  final slideDown =
                      hideFraction * (HarmonyLayoutTokens.dockBarHeight + 36.0);
                  return IgnorePointer(
                    ignoring: hideFraction >= 0.95,
                    child: Opacity(
                      opacity: (1.0 - hideFraction).clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0.0, slideDown),
                        child: dock,
                      ),
                    ),
                  );
                });
              }
              final showBottomBar = _adapter.showBottomBar;
              if (showBottomBar != null) {
                final reduced = HarmonyMotionTokens.isReduced(ctx);
                final duration = HarmonyMotionTokens.duration(
                  HarmonyMotionTokens.navigation,
                  reduced: reduced,
                );
                final curve = HarmonyMotionTokens.pressCurve(reduced: reduced);
                return Obx(() {
                  final visible = showBottomBar.value;
                  return IgnorePointer(
                    ignoring: !visible,
                    child: AnimatedSlide(
                      duration: duration,
                      curve: curve,
                      offset: Offset(0.0, visible ? 0.0 : 1.35),
                      child: AnimatedOpacity(
                        duration: duration,
                        curve: curve,
                        opacity: visible ? 1.0 : 0.0,
                        child: dock,
                      ),
                    ),
                  );
                });
              }
            }
            return dock;
          },
        );
      },
    );
  }

  Widget _buildSideBarIcon({
    required NavigationBarType type,
    bool selected = false,
  }) {
    final icon = selected ? type.selectIcon : type.icon;
    if (type != NavigationBarType.dynamics) {
      return icon;
    }
    return Obx(() {
      final count = _adapter.dynCount.value;
      return Badge(
        isLabelVisible:
            _adapter.dynamicBadgeMode != DynamicBadgeMode.hidden && count > 0,
        label: _adapter.dynamicBadgeMode == DynamicBadgeMode.number
            ? Text(count.toString())
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 6.0),
        child: icon,
      );
    });
  }

  Widget _buildSideBarHeader(bool isDark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _HarmonySidebarAvatar(adapter: _adapter, isDark: isDark),
        const SizedBox(height: 10.0),
        Obx(
          () => HarmonyHeaderMessageButton(
            unreadCount: _adapter.unreadMessageCount,
            buttonSize: 38.0,
            onTap: _adapter.openMessages,
          ),
        ),
        const SizedBox(height: 10.0),
        HarmonyPressable(
          onTap: _adapter.openSearch,
          pressedScale: HarmonyMotionTokens.pressScaleIcon,
          pressedOpacity: HarmonyMotionTokens.pressOpacityIcon,
          semanticLabel: '搜索',
          child: HarmonyGlassCapsule(
            height: 38.0,
            width: 38.0,
            clearSurface: true,
            child: Center(
              child: Icon(
                Icons.search_rounded,
                size: 19.0,
                color: HarmonyTypographyTokens.primary(isDark),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSideBar(bool isDark) {
    final header = _buildSideBarHeader(isDark);
    if (_adapter.navigationBars.length > 1) {
      if (MediaQuery.isTabletOf(context) && _adapter.optTabletNav) {
        return Padding(
          padding: const EdgeInsets.only(top: 25.0),
          child: MediaQuery.removePadding(
            context: context,
            removeRight: true,
            child: Obx(
              () => DrawerTheme(
                data: DrawerThemeData(
                  width:
                      (_adapter.hideSideBarLabel ? 80.0 : 130.0) +
                      _padding.left,
                ),
                child: NavigationDrawer(
                  flex: 5,
                  backgroundColor: Colors.transparent,
                  onDestinationSelected: _adapter.selectTab,
                  selectedIndex: _adapter.selectedIndex.value,
                  header: Expanded(flex: 4, child: header),
                  tilePadding: const EdgeInsets.symmetric(
                    vertical: 5.0,
                    horizontal: 12.0,
                  ),
                  indicatorShape: _adapter.hideSideBarLabel
                      ? const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(12.0)),
                        )
                      : const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(16.0)),
                        ),
                  children: _adapter.navigationBars
                      .map(
                        (NavigationBarType type) => NavigationDrawerDestination(
                          label: _adapter.hideSideBarLabel
                              ? Semantics(
                                  label: type.label,
                                  child: const SizedBox.shrink(),
                                )
                              : Text(type.label),
                          icon: _buildSideBarIcon(type: type),
                          selectedIcon: _buildSideBarIcon(
                            type: type,
                            selected: true,
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
              ),
            ),
          ),
        );
      }
      return Obx(
        () => NavigationRail(
          groupAlignment: 0.5,
          labelType: _adapter.hideSideBarLabel
              ? NavigationRailLabelType.none
              : NavigationRailLabelType.selected,
          leading: header,
          backgroundColor: Colors.transparent,
          onDestinationSelected: _adapter.selectTab,
          selectedIndex: _adapter.selectedIndex.value,
          destinations: _adapter.navigationBars
              .map(
                (NavigationBarType type) => NavigationRailDestination(
                  label: Text(type.label),
                  icon: _buildSideBarIcon(type: type),
                  selectedIcon: _buildSideBarIcon(type: type, selected: true),
                ),
              )
              .toList(growable: false),
        ),
      );
    }
    return Container(
      width: 80.0,
      margin: EdgeInsets.only(top: 12.0 + _padding.top, left: _padding.left),
      child: header,
    );
  }

  Widget _wrapWithSinkLayer({
    required Widget content,
    required bool isDark,
    Widget? Function(double sink)? floatingDockBuilder,
  }) {
    final pageBg = HarmonySurfaceTokens.pageBg(isDark);
    return ColoredBox(
      color: pageBg,
      child: ValueListenableBuilder<double>(
        valueListenable: _sinkListenable,
        builder: (BuildContext ctx, double rawSink, Widget? staticContent) {
          final reduced = HarmonyMotionTokens.isReduced(ctx);
          final sink = reduced ? 0.0 : rawSink.clamp(0.0, 1.0);
          final sinkScale = 1.0 - sink * HarmonyMotionTokens.sinkScaleDelta;
          final sinkRadius = 18.0 * sink;
          final scrimAlpha =
              sink *
              (isDark
                  ? HarmonyMotionTokens.sinkScrimOpacityDark
                  : HarmonyMotionTokens.sinkScrimOpacityLight);

          Widget body = staticContent!;
          if (sink > 0.001) {
            body = Transform.scale(
              scale: sinkScale,
              alignment: Alignment.center,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(sinkRadius),
                child: body,
              ),
            );
          }

          final dockOverlay = floatingDockBuilder?.call(sink);

          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              body,
              if (dockOverlay != null)
                Positioned(
                  left: 0.0,
                  right: 0.0,
                  bottom: 0.0,
                  child: dockOverlay,
                ),
              if (scrimAlpha > 0.001)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: scrimAlpha),
                    ),
                  ),
                ),
            ],
          );
        },
        child: content,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _colorScheme.brightness.isDark;
    final useBottomNav = _adapter.useBottomNav;
    final tabContent = _buildTabContent(context, useBottomNav: useBottomNav);

    Widget shell;
    if (useBottomNav) {
      shell = Material(
        color: HarmonySurfaceTokens.pageBg(isDark),
        child: _wrapWithSinkLayer(
          content: tabContent,
          isDark: isDark,
          floatingDockBuilder: _buildFloatingDock,
        ),
      );
    } else {
      final sideBar = DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(
              color: HarmonySurfaceTokens.divider(isDark),
              width: 0.5,
            ),
          ),
        ),
        child: _buildSideBar(isDark),
      );
      shell = Material(
        color: HarmonySurfaceTokens.pageBg(isDark),
        child: _wrapWithSinkLayer(
          isDark: isDark,
          content: MainLayout(
            sideBar: sideBar,
            bottomNav: null,
            body: Padding(
              padding: EdgeInsets.only(
                top: _padding.top,
                right: _padding.right,
              ),
              child: tabContent,
            ),
          ),
        ),
      );
    }

    shell = PopScope(
      canPop: false,
      onPopInvokedWithResult: _onPopInvokedWithResult,
      child: shell,
    );

    if (PlatformUtils.isMobile) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarBrightness: _colorScheme.brightness,
          statusBarIconBrightness: _colorScheme.brightness.reverse,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: _colorScheme.brightness.reverse,
        ),
        child: shell,
      );
    }

    return shell;
  }
}

class _HarmonySidebarAvatar extends StatelessWidget {
  const _HarmonySidebarAvatar({required this.adapter, required this.isDark});

  final HarmonyMainAdapter adapter;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return HarmonyPressable(
      onTap: adapter.toMinePage,
      pressedScale: HarmonyMotionTokens.pressScaleIcon,
      pressedOpacity: HarmonyMotionTokens.pressOpacity,
      semanticLabel: '个人中心',
      child: Obx(() {
        final loggedIn = adapter.isLogin.value;
        final face = adapter.userFace.value;
        final incognito = adapter.isAnonymous.value;
        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark
                      ? const Color(0x4DFFFFFF)
                      : const Color(0xCCFFFFFF),
                  width: 1.1,
                ),
                color: HarmonySurfaceTokens.insetBg(isDark),
              ),
              child: SizedBox(
                width: 38.0,
                height: 38.0,
                child: ClipOval(
                  child: loggedIn && face.isNotEmpty
                      ? NetworkImgLayer(
                          type: ImageType.avatar,
                          width: 38.0,
                          height: 38.0,
                          src: face,
                        )
                      : Icon(Icons.person_rounded, size: 22.0, color: accent),
                ),
              ),
            ),
            if (loggedIn && incognito)
              Positioned(
                right: -4.0,
                bottom: -4.0,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: HarmonySurfaceTokens.elevatedBg(isDark),
                      border: Border.all(
                        color: HarmonySurfaceTokens.cardBorder(isDark),
                        width: 0.75,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(2.0),
                      child: Icon(
                        MdiIcons.incognito,
                        size: 13.0,
                        color: HarmonyTypographyTokens.primary(isDark),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}
