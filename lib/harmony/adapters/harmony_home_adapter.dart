import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/harmony/harmony_overrides.dart';
import 'package:PiliPlus/harmony/widgets/harmony_floating_dock.dart';
import 'package:PiliPlus/models/common/bar_hide_type.dart';
import 'package:PiliPlus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Shared notifier driving the mirrored launcher-style background sink
/// (`1.0 -> 0.94` scale, ambient scrim, header fade, floating dock drop+fade)
/// ported from `videoBgSink` in `biliharmony@5a045bc` `Index.ets`.
///
/// Combines explicit caller-driven progress ([setProgress]) with automatic
/// secondary-route animation tracking ([setRouteProgress]) via `max`, so video
/// detail hero pushes sink the root shell whether driven manually or by route
/// transitions.
class HarmonySinkProgress extends ValueNotifier<double> {
  HarmonySinkProgress({double initialValue = 0.0})
    : _manualProgress = initialValue.clamp(0.0, 1.0),
      super(initialValue.clamp(0.0, 1.0));

  HarmonySinkProgress._() : _manualProgress = 0.0, super(0.0);

  /// Process-wide sink progress notifier observed by `HarmonyMainShell` and
  /// `HarmonyHomePage`.
  static final HarmonySinkProgress instance = HarmonySinkProgress._();

  double _manualProgress;
  double _routeProgress = 0.0;

  @override
  set value(double newValue) {
    _manualProgress = newValue.clamp(0.0, 1.0);
    _syncEffectiveValue();
  }

  /// Sets explicit sink progress in `[0.0, 1.0]`.
  void setProgress(double progress) {
    _manualProgress = progress.clamp(0.0, 1.0);
    _syncEffectiveValue();
  }

  /// Updates the route-transition-driven sink progress in `[0.0, 1.0]`.
  void setRouteProgress(double progress) {
    _routeProgress = progress.clamp(0.0, 1.0);
    _syncEffectiveValue();
  }

  /// Resets both manual and route-driven sink progress to `0.0`.
  void reset() {
    _manualProgress = 0.0;
    _routeProgress = 0.0;
    super.value = 0.0;
  }

  void _syncEffectiveValue() {
    final next = math.max(_manualProgress, _routeProgress).clamp(0.0, 1.0);
    if ((super.value - next).abs() > 0.0005 || next == 0.0 || next == 1.0) {
      super.value = next;
    }
  }
}

/// Reactive handedness preference ported from `Handedness.ets`.
///
/// `false` = right-handed (avatar on left, search capsule on right);
/// `true` = left-handed (search capsule on left, avatar on right).
abstract final class HarmonyHandedness {
  static final ValueNotifier<bool> isLeftHanded = ValueNotifier<bool>(false);

  static void setLeftHanded(bool value) {
    if (isLeftHanded.value != value) {
      isLeftHanded.value = value;
    }
  }

  static void toggle() {
    isLeftHanded.value = !isLeftHanded.value;
  }
}

/// Scroll-driven top header collapse progress (`0.0` expanded -> `1.0` collapsed)
/// ported directly from `AppTheme.updateHeaderFade` in `biliharmony@5a045bc`.
///
/// Downward scrolling accumulates across `70vp` for a full collapse, while
/// upward scrolling recovers at `3x` speed so the search capsule reappears
/// immediately without sluggishness.
class HarmonyHeaderFadeController extends ValueNotifier<double> {
  HarmonyHeaderFadeController({this.collapseDistance = 70.0})
    : assert(collapseDistance > 0.0),
      super(0.0);

  final double collapseDistance;
  double _scrollAccum = 0.0;

  /// Applies a single vertical scroll delta (`> 0` scrolling down, `< 0` up).
  void updateByDelta(double scrollDelta) {
    if (!scrollDelta.isFinite || scrollDelta == 0.0) {
      return;
    }
    final responsiveOffset = scrollDelta < 0.0
        ? scrollDelta * 3.0
        : scrollDelta;
    _scrollAccum = (_scrollAccum + responsiveOffset).clamp(
      0.0,
      collapseDistance,
    );
    final next = (_scrollAccum / collapseDistance).clamp(0.0, 1.0);
    if (next != value &&
        ((value - next).abs() > 0.015 || next == 0.0 || next == 1.0)) {
      value = next;
    }
  }

  /// Resets the header to fully expanded (`0.0`).
  void reset() {
    _scrollAccum = 0.0;
    if (value != 0.0) {
      value = 0.0;
    }
  }
}

/// Result of resolving a navigation tab's page widget.
@immutable
class HarmonyResolvedTabPage {
  const HarmonyResolvedTabPage({
    required this.page,
    required this.isHarmonyOverride,
  });

  final Widget page;
  final bool isHarmonyOverride;
}

/// Isolation adapter encapsulating ALL accesses to PiliPlus's [MainController],
/// [NavigationBarType], `AccountService`, and `MineController.anonymity`.
class HarmonyMainAdapter {
  HarmonyMainAdapter({MainController? controller})
    : controller = controller ?? Get.putOrFind(MainController.new);

  final MainController controller;

  List<NavigationBarType> get navigationBars => controller.navigationBars;

  RxInt get selectedIndex => controller.selectedIndex;

  int get currentIndex => controller.selectedIndex.value;

  NavigationBarType? get currentNav {
    final bars = controller.navigationBars;
    final idx = controller.selectedIndex.value;
    if (idx < 0 || idx >= bars.length) {
      return null;
    }
    return bars[idx];
  }

  /// Underlying `TabController` (when [mainTabBarView] is true) or
  /// `PageController` (otherwise).
  dynamic get pageController => controller.controller;

  bool get mainTabBarView => controller.mainTabBarView;

  bool get useSideBar => controller.useSideBar;

  bool get hideSideBarLabel => controller.hideSideBarLabel;

  bool get optTabletNav => controller.optTabletNav;

  bool get useBottomNav => controller.useBottomNav;

  bool get isPortrait => controller.isPortrait;

  set isPortrait(bool value) => controller.isPortrait = value;

  bool get hideBottomBar => controller.hideBottomBar;

  BarHideType get barHideType => controller.barHideType;

  RxDouble? get barOffset => controller.barOffset;

  RxBool? get showBottomBar => controller.showBottomBar;

  bool get directExitOnBack => controller.directExitOnBack;

  bool get hasHome => controller.hasHome;

  bool get hasDyn => controller.hasDyn;

  RxInt get dynCount => controller.dynCount;

  DynamicBadgeMode get dynamicBadgeMode => controller.dynamicBadgeMode;

  DynamicBadgeMode get msgBadgeMode => controller.msgBadgeMode;

  RxnString get msgUnReadCount => controller.msgUnReadCount;

  RxBool get isLogin => controller.accountService.isLogin;

  RxString get userFace => controller.accountService.face;

  RxBool get isAnonymous => MineController.anonymity;

  /// Numeric unread message count parsed from `MainController.msgUnReadCount`.
  ///
  /// Returns `0` when logged out or when `msgBadgeMode == DynamicBadgeMode.hidden`.
  int get unreadMessageCount {
    if (!controller.accountService.isLogin.value ||
        controller.msgBadgeMode == DynamicBadgeMode.hidden) {
      return 0;
    }
    final raw = controller.msgUnReadCount.value;
    if (raw == null || raw.isEmpty) {
      return 0;
    }
    if (raw.endsWith('+')) {
      return 100;
    }
    return int.tryParse(raw) ?? 0;
  }

  /// Normalized `[0.0, 1.0]` bottom-dock hide progress from `barOffset` when
  /// using sync bar hiding.
  double get syncDockHideFraction {
    final offset = controller.barOffset;
    if (!controller.hideBottomBar || offset == null) {
      return 0.0;
    }
    return (offset.value / Style.topBarHeight).clamp(0.0, 1.0);
  }

  void selectTab(int index) {
    if (index < 0 || index >= controller.navigationBars.length) {
      return;
    }
    controller.setIndex(index);
  }

  void toMinePage() => controller.toMinePage();

  void openSearch({String? hintText}) {
    Get.toNamed(
      '/search',
      parameters: (hintText != null && hintText.isNotEmpty)
          ? <String, String>{'hintText': hintText}
          : null,
    );
  }

  void openMessages() {
    if (controller.accountService.isLogin.value) {
      controller
        ..clearUnreadMsg()
        ..lastCheckUnreadAt = DateTime.now().millisecondsSinceEpoch;
      Get.toNamed('/whisper');
    } else {
      Get.toNamed('/loginPage');
    }
  }

  void onResumeOrReturn() {
    controller
      ..checkUnreadDynamic()
      ..checkDefaultSearch(true)
      ..checkUnread(controller.useBottomNav);
  }

  void resetBarsOnReturnToHome() {
    controller
      ..setIndex(0)
      ..barOffset?.value = 0.0
      ..showBottomBar?.value = true
      ..setSearchBar();
  }

  bool refreshRecommendations() => controller.refreshRecommendations();

  /// Unread badge count for a bottom dock item.
  int badgeCountForNav(NavigationBarType type) {
    if (type == NavigationBarType.dynamics &&
        controller.dynamicBadgeMode != DynamicBadgeMode.hidden) {
      return controller.dynCount.value;
    }
    return 0;
  }

  /// Maps PiliPlus's configured `navigationBars` to [HarmonyDockItem] descriptors.
  List<HarmonyDockItem> buildDockItems() {
    return controller.navigationBars
        .map((NavigationBarType type) {
          final (IconData icon, IconData selectedIcon) = switch (type) {
            NavigationBarType.home => (Icons.home_outlined, Icons.home),
            NavigationBarType.dynamics => (
              CustomIcons.motion_photos_on_outlined,
              CustomIcons.motion_photos_on,
            ),
            NavigationBarType.mine => (
              Icons.person_outline,
              Icons.person_rounded,
            ),
          };
          return HarmonyDockItem(
            label: type.label,
            icon: icon,
            selectedIcon: selectedIcon,
            badgeCount: badgeCountForNav(type),
          );
        })
        .toList(growable: false);
  }

  /// Resolves the page widget for [type], delegating Home (`/home`) and
  /// Dynamics (`/dynamics`) — as well as Mine (`/mine`) if ever registered — to
  /// registered `HarmonyOverrides` pages, and falling back cleanly to upstream
  /// pages when unregistered.
  HarmonyResolvedTabPage resolveTabPage(
    BuildContext context,
    NavigationBarType type, {
    WidgetBuilder? homeFallback,
  }) {
    final routeName = switch (type) {
      NavigationBarType.home => '/home',
      NavigationBarType.dynamics => '/dynamics',
      NavigationBarType.mine => '/mine',
    };
    final upstreamFallback = type.page;
    final resolved = HarmonyOverrides.resolveHarmonyPage(
      routeName,
      () => upstreamFallback,
      context: context,
    );
    if (!identical(resolved, upstreamFallback)) {
      return HarmonyResolvedTabPage(page: resolved, isHarmonyOverride: true);
    }
    if (type == NavigationBarType.home && homeFallback != null) {
      return HarmonyResolvedTabPage(
        page: homeFallback(context),
        isHarmonyOverride: true,
      );
    }
    return HarmonyResolvedTabPage(
      page: upstreamFallback,
      isHarmonyOverride: false,
    );
  }
}

/// Isolation adapter encapsulating ALL accesses to PiliPlus's [HomeController]
/// and [HomeTabType].
class HarmonyHomeAdapter {
  HarmonyHomeAdapter({HomeController? controller})
    : controller = controller ?? Get.putOrFind(HomeController.new);

  static const String defaultSearchPlaceholder = '搜视频、番剧或 UP 主';

  final HomeController controller;

  List<HomeTabType> get tabs => controller.tabs;

  TabController get tabController => controller.tabController;

  bool get hideTopBar => controller.hideTopBar;

  RxBool? get showTopBar => controller.showTopBar;

  bool get enableSearchWord => controller.enableSearchWord;

  RxString get defaultSearch => controller.defaultSearch;

  /// Resolved placeholder text for the liquid-glass search capsule.
  ///
  /// Always reads [HomeController.defaultSearch] before returning so callers
  /// wrapped in `Obx` never trigger GetX's "no observable used" assertion when
  /// `enableSearchWord` is `false` (PiliPlus's default on first launch).
  String get resolvedSearchHint {
    final word = controller.defaultSearch.value.trim();
    if (!controller.enableSearchWord) {
      return defaultSearchPlaceholder;
    }
    return word.isEmpty ? defaultSearchPlaceholder : word;
  }

  /// Handles tapping a sub-tab pill: triggers haptic feedback, scrolls to top
  /// when re-tapping the active tab, or animates to [index] otherwise.
  void onTabTap(int index) {
    if (index < 0 || index >= controller.tabs.length) {
      return;
    }
    feedBack();
    if (!controller.tabController.indexIsChanging &&
        controller.tabController.index == index) {
      controller.animateToTop();
    } else {
      controller.tabController.animateTo(index);
    }
  }

  void animateToTop() => controller.animateToTop();

  Future<void> onRefresh() => controller.onRefresh();

  Future<void> showRefresh() => controller.showRefresh();

  void toTopOrRefresh() => controller.toTopOrRefresh();

  /// Opens PiliPlus's `/search` route with the active default search hint.
  void openSearch() {
    Get.toNamed(
      '/search',
      parameters: controller.enableSearchWord
          ? <String, String>{'hintText': controller.defaultSearch.value}
          : null,
    );
  }

  /// Jumps directly to the `HomeTabType.rank` (分区) tab if present in [tabs].
  bool jumpToRankTab() {
    final rankIndex = controller.tabs.indexOf(HomeTabType.rank);
    if (rankIndex < 0) {
      return false;
    }
    feedBack();
    controller.tabController.animateTo(rankIndex);
    return true;
  }
}
