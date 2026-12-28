import 'package:PiliPlus/harmony/adapters/harmony_video_adapter.dart';
import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/pages/video/harmony_video_toolbar.dart';
import 'package:PiliPlus/harmony/theme/harmony_theme.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/pages/video/view.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

/// Inherited scope exposing the active [HarmonyVideoAdapter] and a ready-to-use
/// [HarmonyVideoToolbar] builder delegate to descendants of
/// [HarmonyVideoDetailPage].
class HarmonyVideoDetailScope extends InheritedWidget {
  const HarmonyVideoDetailScope({
    super.key,
    required this.adapter,
    required this.routeTransitionProgress,
    required this.backgroundSinkProgress,
    required this.reduceMotion,
    required super.child,
  });

  /// Non-owning adapter bound to the current video route's `heroTag`.
  final HarmonyVideoAdapter adapter;

  /// Current route entrance progress (`0.0` off-screen -> `1.0` settled).
  final double routeTransitionProgress;

  /// Current background sink progress (`0.0` foreground -> `1.0` sunk under a
  /// pushed route above this video detail page).
  final double backgroundSinkProgress;

  /// Whether reduced motion is active for this video detail route.
  final bool reduceMotion;

  /// Builds a [HarmonyVideoToolbar] bound to [adapter].
  Widget buildToolbar({
    List<String>? tabs,
    bool showDanmakuControls = true,
    bool showDragHandle = false,
    bool needIndicator = true,
    bool preferNestedAnimToTop = false,
    Color? backgroundColor,
    ValueChanged<int>? onTabTap,
  }) {
    return HarmonyVideoToolbar(
      adapter: adapter,
      tabs: tabs,
      showDanmakuControls: showDanmakuControls,
      showDragHandle: showDragHandle,
      needIndicator: needIndicator,
      preferNestedAnimToTop: preferNestedAnimToTop,
      backgroundColor: backgroundColor,
      onTabTap: onTabTap,
    );
  }

  static HarmonyVideoDetailScope? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<HarmonyVideoDetailScope>();
  }

  @override
  bool updateShouldNotify(HarmonyVideoDetailScope oldWidget) {
    return adapter.heroTag != oldWidget.adapter.heroTag ||
        routeTransitionProgress != oldWidget.routeTransitionProgress ||
        backgroundSinkProgress != oldWidget.backgroundSinkProgress ||
        reduceMotion != oldWidget.reduceMotion;
  }
}

/// HarmonyOS video detail route shell for `'/videoV'`.
///
/// ## Composition Choice (Zero Player State Duplication)
/// Upstream [VideoDetailPageV] manages ~1,750 lines of tightly coupled playback
/// infrastructure: GetX controller creation & disposal tagged by `heroTag`
/// (`VideoDetailController`, `UgcIntroController` / `PgcIntroController` /
/// `LocalIntroController`, `VideoReplyController`), `PlPlayerController`
/// listeners and heartbeats, `RouteAwareMixin`, `WidgetsBindingObserver`,
/// Android/Desktop PiP, 6 responsive orientation layouts (`V`, `HLV`, `HLH`,
/// `HS`, `SH`, `SV`), `ExtendedNestedScrollView` + `VideoHeader` dynamic aspect
/// collapse, interactive SteinEdge choices, SponsorBlock skip overlays, and
/// `MiniScaffold` in-sheet panels (`childKey`).
///
/// Rather than forking those 1,750 lines (which would drift and break on every
/// upstream player update) or floating an external toolbar overlay that would
/// desync during nested header collapse or cover `MiniScaffold` bottom sheets,
/// [HarmonyVideoDetailPage] composes the real [VideoDetailPageV] directly inside
/// a clean HarmonyOS shell that provides:
/// 1. **HarmonyOS Video Visual Theme Scope** ([buildHarmonyVideoTheme]):
///    - OLED pure-black `#000000` dark canvas (and crisp light canvas)
///    - Transparent `TabBarThemeData` with `NoSplash.splashFactory` and
///      transparent `overlayColor` (eliminating Material 3's pink click box)
///    - [HarmonyTabPillIndicator] (`20 x 3` rounded accent pill matching
///      `DetailTabBar` in `biliharmony`'s `VideoDetail.ets`)
///    - Zero-splash `TextButtonThemeData` / `IconButtonThemeData` and rounded
///      HDS `BottomSheetThemeData`
/// 2. **OLED Backdrop & Status Bar Styling**:
///    - Pure black backdrop behind the video route so rounded-corner flight
///      during [HarmonySinkPageRoute] never reveals white corner bleed.
/// 3. **Route Transition & Sink Coordination**:
///    - Subscribes to `ModalRoute.of(context)` animations without touching
///      `VideoDetailPageV`'s `RouteAwareMixin` (`didPushNext` / `didPopNext`),
///      publishing live transition/sink progress and [HarmonyVideoAdapter] via
///      [HarmonyVideoDetailScope].
class HarmonyVideoDetailPage extends StatefulWidget {
  const HarmonyVideoDetailPage({super.key, this.heroTag, this.child});

  /// Optional explicit `heroTag`; defaults to `Get.arguments['heroTag']`.
  final String? heroTag;

  /// Optional embedded video page widget; defaults to `const VideoDetailPageV()`.
  final Widget? child;

  /// Convenience builder for rendering [HarmonyVideoToolbar] from any
  /// descendant inside [HarmonyVideoDetailPage].
  static Widget buildToolbar(
    BuildContext context, {
    List<String>? tabs,
    bool showDanmakuControls = true,
    bool showDragHandle = false,
    bool needIndicator = true,
    bool preferNestedAnimToTop = false,
    Color? backgroundColor,
    ValueChanged<int>? onTabTap,
  }) {
    final scope = HarmonyVideoDetailScope.maybeOf(context);
    if (scope != null) {
      return scope.buildToolbar(
        tabs: tabs,
        showDanmakuControls: showDanmakuControls,
        showDragHandle: showDragHandle,
        needIndicator: needIndicator,
        preferNestedAnimToTop: preferNestedAnimToTop,
        backgroundColor: backgroundColor,
        onTabTap: onTabTap,
      );
    }
    return HarmonyVideoToolbar(
      adapter: HarmonyVideoAdapter(),
      tabs: tabs,
      showDanmakuControls: showDanmakuControls,
      showDragHandle: showDragHandle,
      needIndicator: needIndicator,
      preferNestedAnimToTop: preferNestedAnimToTop,
      backgroundColor: backgroundColor,
      onTabTap: onTabTap,
    );
  }

  /// Applies HarmonyOS 7 video-detail visual overrides (OLED canvas,
  /// zero-splash transparent `TabBarThemeData` with [HarmonyTabPillIndicator],
  /// and crisp editorial typography) on top of [base].
  static ThemeData buildHarmonyVideoTheme(
    ThemeData base, {
    bool? glassEnabled,
  }) {
    final effectiveGlass = glassEnabled ?? HarmonyPlatform.glassEnabled.value;
    final harmonized = HarmonyTheme.apply(base, glassEnabled: effectiveGlass);
    final isDark = harmonized.brightness == Brightness.dark;
    final accent = harmonized.colorScheme.primary;
    final canvasBg = isDark
        ? HarmonySurfaceTokens.pageBg(true)
        : const Color(0xFFFFFFFF);
    final activeTabColor = isDark
        ? const Color(0xFFF1F3F6)
        : const Color(0xFF14171C);
    final inactiveTabColor = isDark
        ? const Color(0xFF8C929D)
        : const Color(0xFF6E7580);
    final dividerColor = HarmonySurfaceTokens.divider(isDark);

    return harmonized.copyWith(
      scaffoldBackgroundColor: canvasBg,
      canvasColor: canvasBg,
      dividerColor: dividerColor,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      colorScheme: harmonized.colorScheme.copyWith(
        surface: canvasBg,
        surfaceContainerLowest: canvasBg,
        surfaceTint: Colors.transparent,
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        dividerHeight: 0.0,
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        indicator: HarmonyTabPillIndicator(color: accent),
        indicatorSize: TabBarIndicatorSize.label,
        labelColor: activeTabColor,
        unselectedLabelColor: inactiveTabColor,
        labelStyle: TextStyle(
          fontSize: 15.0,
          fontWeight: FontWeight.w500,
          color: activeTabColor,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w400,
          color: inactiveTabColor,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
          foregroundColor: WidgetStatePropertyAll<Color>(
            HarmonyTypographyTokens.secondary(isDark),
          ),
        ),
      ),
      iconButtonTheme: const IconButtonThemeData(
        style: ButtonStyle(
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStatePropertyAll<Color>(Colors.transparent),
        ),
      ),
      bottomSheetTheme: harmonized.bottomSheetTheme.copyWith(
        backgroundColor: HarmonySurfaceTokens.sheetBg(
          isDark,
          glassOn: effectiveGlass,
        ),
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(HarmonySurfaceTokens.radiusGroup),
          ),
        ),
      ),
    );
  }

  @override
  State<HarmonyVideoDetailPage> createState() => _HarmonyVideoDetailPageState();
}

class _HarmonyVideoDetailPageState extends State<HarmonyVideoDetailPage> {
  late HarmonyVideoAdapter _adapter;
  late final Widget _videoPage;

  Animation<double>? _routeAnimation;
  Animation<double>? _secondaryAnimation;
  double _routeProgress = 1.0;
  double _sinkProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _adapter = HarmonyVideoAdapter(heroTag: widget.heroTag);
    _videoPage = widget.child ?? const VideoDetailPageV();
    HarmonyPlatform.glassEnabled.addListener(_handlePlatformPreferenceChanged);
    HarmonyPlatform.reduceMotion.addListener(_handlePlatformPreferenceChanged);
  }

  @override
  void didUpdateWidget(covariant HarmonyVideoDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.heroTag != oldWidget.heroTag) {
      _adapter = HarmonyVideoAdapter(heroTag: widget.heroTag);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    _bindRouteAnimations(route?.animation, route?.secondaryAnimation);
  }

  void _bindRouteAnimations(
    Animation<double>? primary,
    Animation<double>? secondary,
  ) {
    if (!identical(_routeAnimation, primary)) {
      _routeAnimation?.removeListener(_handleRouteAnimationTick);
      _routeAnimation = primary;
      _routeAnimation?.addListener(_handleRouteAnimationTick);
    }
    if (!identical(_secondaryAnimation, secondary)) {
      _secondaryAnimation?.removeListener(_handleRouteAnimationTick);
      _secondaryAnimation = secondary;
      _secondaryAnimation?.addListener(_handleRouteAnimationTick);
    }
    _syncRouteProgress(notify: false);
  }

  void _handleRouteAnimationTick() {
    _syncRouteProgress(notify: true);
  }

  void _syncRouteProgress({required bool notify}) {
    final nextPrimary = (_routeAnimation?.value ?? 1.0).clamp(0.0, 1.0);
    final nextSecondary = (_secondaryAnimation?.value ?? 0.0).clamp(0.0, 1.0);
    if ((nextPrimary - _routeProgress).abs() < 0.005 &&
        (nextSecondary - _sinkProgress).abs() < 0.005) {
      return;
    }
    _routeProgress = nextPrimary;
    _sinkProgress = nextSecondary;
    if (notify && mounted) {
      setState(() {});
    }
  }

  void _handlePlatformPreferenceChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeListener(_handleRouteAnimationTick);
    _secondaryAnimation?.removeListener(_handleRouteAnimationTick);
    HarmonyPlatform.glassEnabled.removeListener(
      _handlePlatformPreferenceChanged,
    );
    HarmonyPlatform.reduceMotion.removeListener(
      _handlePlatformPreferenceChanged,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parentTheme = Theme.of(context);
    final videoTheme = HarmonyVideoDetailPage.buildHarmonyVideoTheme(
      parentTheme,
      glassEnabled: HarmonyPlatform.glassEnabled.value,
    );
    final reduceMotion = HarmonyMotionTokens.isReduced(context);

    return HarmonyVideoDetailScope(
      adapter: _adapter,
      routeTransitionProgress: _routeProgress,
      backgroundSinkProgress: _sinkProgress,
      reduceMotion: reduceMotion,
      child: Theme(
        data: videoTheme,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
          ),
          child: ColoredBox(color: Colors.black, child: _videoPage),
        ),
      ),
    );
  }
}
