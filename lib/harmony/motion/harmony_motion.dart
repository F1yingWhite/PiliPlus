import 'dart:math' as math;

import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:get/get.dart' show GetPageRoute;
import 'package:material_ui/material_ui.dart';

/// Physics-backed [Curve] matching ArkUI's `curves.springMotion(response, dampingFraction)`.
///
/// Converts `(response, dampingFraction)` into a standard damped harmonic
/// oscillator (`omega = 2 * pi / response`, `stiffness = omega^2`,
/// `damping = 2 * dampingFraction * omega`, `mass = 1.0`) and evaluates the
/// normalized trajectory across `[0, 1]`.
class HarmonySpringCurve extends Curve {
  HarmonySpringCurve({
    required this.response,
    required this.dampingFraction,
    this.durationSeconds = 0.42,
  }) : assert(response > 0),
       assert(dampingFraction > 0),
       assert(durationSeconds > 0),
       _simulation = _buildSimulation(response, dampingFraction);

  /// ArkUI `curves.springMotion(0.35, 0.99)` — critically damped launcher hero
  /// and video background sink spring (`Index.ets` & `VideoHeroTransitionController.ets`).
  factory HarmonySpringCurve.launcherHero() => HarmonySpringCurve(
    response: 0.35,
    dampingFraction: 0.99,
    durationSeconds: 0.42,
  );

  /// ArkUI `curves.springMotion(0.32, 0.68)` — playful bottom dock tab bounce
  /// (`Index.ets` `TabBarItem`).
  factory HarmonySpringCurve.tabBounce() => HarmonySpringCurve(
    response: 0.32,
    dampingFraction: 0.68,
    durationSeconds: 0.36,
  );

  final double response;
  final double dampingFraction;
  final double durationSeconds;
  final SpringSimulation _simulation;

  static SpringSimulation _buildSimulation(
    double response,
    double dampingFraction,
  ) {
    final description = HarmonyMotionTokens.springDescription(
      response: response,
      dampingFraction: dampingFraction,
    );
    return SpringSimulation(description, 0.0, 1.0, 0.0);
  }

  @override
  double transformInternal(double t) {
    if (t <= 0.0) return 0.0;
    if (t >= 1.0) return 1.0;
    return _simulation.x(t * durationSeconds);
  }
}

/// Core timing, curve, spring, and press micro-interaction tokens ported from
/// `biliharmony` `MotionTokens.ets`.
abstract final class HarmonyMotionTokens {
  // Shared durations (milliseconds)
  static const Duration feedback = Duration(milliseconds: 120);
  static const Duration content = Duration(milliseconds: 180);
  static const Duration contentExit = Duration(milliseconds: 110);
  static const Duration appearScaleIn = Duration(milliseconds: 200);
  static const Duration appearScaleOut = Duration(milliseconds: 120);
  static const Duration sheet = Duration(milliseconds: 240);
  static const Duration sheetExit = Duration(milliseconds: 160);
  static const Duration navigation = Duration(milliseconds: 260);
  static const Duration playerPanel = Duration(milliseconds: 200);
  static const Duration playerControlsShow = Duration(milliseconds: 120);
  static const Duration playerControlsHide = Duration(milliseconds: 150);
  static const Duration reducedAppear = Duration(milliseconds: 80);

  // Press feedback scales & opacities (`MotionTokens.ets` & `Index.ets`)
  static const double pressScaleCard = 0.97;
  static const double pressScaleSurface = 0.975;
  static const double pressScaleButton = 0.94;
  static const double pressScaleDockItem = 0.93;
  static const double pressScaleIcon = 0.90;
  static const double tabTapBounceScale = 0.78;
  static const Duration tabTapBounceHold = Duration(milliseconds: 30);

  static const double pressOpacity = 0.86;
  static const double pressOpacitySurface = 0.92;
  static const double pressOpacityIcon = 0.78;

  // Video background sink constants (`Index.ets`)
  static const double sinkScaleDelta = 0.06; // 1.0 -> 0.94
  static const double sinkHeaderOpacityDelta = 0.55; // 1.0 -> 0.45
  static const double sinkDockTranslateY = 8.0; // 0 -> +8vp
  static const double sinkScrimOpacityDark = 0.24;
  static const double sinkScrimOpacityLight = 0.10;

  /// ArkUI `Curve.Friction` (`cubic-bezier(0.2, 0.0, 0.2, 1.0)`).
  static const Curve frictionCurve = Cubic(0.2, 0.0, 0.2, 1.0);

  /// ArkUI `Curve.Sharp` (`cubic-bezier(0.33, 0.0, 0.67, 1.0)`).
  static const Curve sharpCurve = Cubic(0.33, 0.0, 0.67, 1.0);

  /// Launcher hero & video sink critically damped spring (`springMotion(0.35, 0.99)`).
  static final Curve launcherHeroCurve = HarmonySpringCurve.launcherHero();

  /// Floating dock icon tap bounce spring (`springMotion(0.32, 0.68)`).
  static final Curve tabBounceCurve = HarmonySpringCurve.tabBounce();

  /// Builds a Flutter [SpringDescription] matching ArkUI's
  /// `curves.springMotion(response, dampingFraction)`.
  static SpringDescription springDescription({
    double response = 0.35,
    double dampingFraction = 0.99,
    double mass = 1.0,
  }) {
    final omega = (2.0 * math.pi) / response;
    final stiffness = mass * omega * omega;
    return SpringDescription.withDampingRatio(
      mass: mass,
      stiffness: stiffness,
      ratio: dampingFraction,
    );
  }

  /// True when either system accessibility disable-animations or
  /// [HarmonyPlatform.reduceMotion] is active.
  static bool isReduced([BuildContext? context]) {
    if (HarmonyPlatform.reduceMotion.value) {
      return true;
    }
    if (context != null) {
      return MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    }
    return false;
  }

  /// Returns [Duration.zero] when [reduced] is true, otherwise [normal].
  static Duration duration(Duration normal, {bool reduced = false}) =>
      reduced ? Duration.zero : normal;

  /// Returns `1.0` when [reduced] is true, otherwise [scale].
  static double pressScale(double scale, {bool reduced = false}) =>
      reduced ? 1.0 : scale;

  /// Returns [Curves.linear] when [reduced] is true, otherwise [frictionCurve].
  static Curve pressCurve({bool reduced = false}) =>
      reduced ? Curves.linear : frictionCurve;
}

/// Tab indicator & page-switch motion ported from `TabMotion.ets`.
abstract final class HarmonyTabMotion {
  static Duration duration({bool reduced = false}) =>
      HarmonyMotionTokens.duration(
        HarmonyMotionTokens.navigation,
        reduced: reduced,
      );

  static Curve curve({bool reduced = false}) =>
      HarmonyMotionTokens.pressCurve(reduced: reduced);

  /// Maps `(index, pagePosition, count)` to a continuous clamped tab position
  /// (`TabMotion.contentPosition`).
  static double contentPosition({
    required int index,
    required double pagePosition,
    required int count,
  }) {
    final last = count > 0 ? (count - 1).toDouble() : 0.0;
    final offset = pagePosition.isFinite ? pagePosition : 0.0;
    final value = index.toDouble() - offset;
    return value.clamp(0.0, last);
  }
}

/// Hero transition parameter table ported from `CARD_HERO_MOTION` in
/// `VideoHeroTransitionController.ets`.
@immutable
class HarmonyCardHeroMotion {
  const HarmonyCardHeroMotion({
    this.gateFallback = const Duration(milliseconds: 560),
    this.wholeCardExpand = const Duration(milliseconds: 420),
    this.wholeCardContent = const Duration(milliseconds: 180),
    this.wholeCardSnapshotFade = const Duration(milliseconds: 160),
    this.wholeCardSnapshotFadeDelay = const Duration(milliseconds: 20),
    this.cardFlight = const Duration(milliseconds: 380),
    this.cardContent = const Duration(milliseconds: 180),
    this.cardContentDelay = const Duration(milliseconds: 60),
    this.cardCoverRadius = 10.0,
    this.popDuration = const Duration(milliseconds: 460),
    this.wholeCardCollapse = const Duration(milliseconds: 420),
    this.exitSnapshotIn = const Duration(milliseconds: 160),
    this.exitSnapshotInDelay = const Duration(milliseconds: 30),
    this.exitContentOut = const Duration(milliseconds: 120),
    this.cardExitContent = const Duration(milliseconds: 150),
    this.cardExitFlight = const Duration(milliseconds: 380),
    this.cardCornerRadius = 6.0,
  });

  static const HarmonyCardHeroMotion standard = HarmonyCardHeroMotion();

  final Duration gateFallback;
  final Duration wholeCardExpand;
  final Duration wholeCardContent;
  final Duration wholeCardSnapshotFade;
  final Duration wholeCardSnapshotFadeDelay;
  final Duration cardFlight;
  final Duration cardContent;
  final Duration cardContentDelay;
  final double cardCoverRadius;
  final Duration popDuration;
  final Duration wholeCardCollapse;
  final Duration exitSnapshotIn;
  final Duration exitSnapshotInDelay;
  final Duration exitContentOut;
  final Duration cardExitContent;
  final Duration cardExitFlight;
  final double cardCornerRadius;
}

/// Generation-guarded player controls visibility motion controller ported from
/// `PlayerControlsMotion.ets`.
///
/// Prevents a stale fade-out completion callback from unmounting controls that
/// have already been reopened.
class HarmonyPlayerControlsMotion {
  HarmonyPlayerControlsMotion({
    required this.onMountChanged,
    required this.onOpacityChanged,
    required this.onAnimate,
  });

  final ValueChanged<bool> onMountChanged;
  final ValueChanged<double> onOpacityChanged;
  final void Function(
    Duration duration,
    VoidCallback update,
    VoidCallback onFinish,
  )
  onAnimate;

  int _generation = 0;
  bool _active = false;
  bool _disposed = true;

  void reset(bool visible) {
    _generation++;
    _disposed = false;
    _active = visible;
    onMountChanged(visible);
    onOpacityChanged(visible ? 1.0 : 0.0);
  }

  void update(bool visible, {bool reduced = false}) {
    if (_disposed || (visible == _active && !reduced)) {
      return;
    }
    _active = visible;
    final generation = ++_generation;
    if (reduced) {
      onOpacityChanged(visible ? 1.0 : 0.0);
      onMountChanged(visible);
      return;
    }
    if (visible) {
      onMountChanged(true);
    }
    final duration = visible
        ? HarmonyMotionTokens.playerControlsShow
        : HarmonyMotionTokens.playerControlsHide;
    onAnimate(duration, () => onOpacityChanged(visible ? 1.0 : 0.0), () {
      if (!_disposed && generation == _generation && !_active) {
        onMountChanged(false);
      }
    });
  }

  void dispose() {
    _disposed = true;
    _generation++;
  }
}

/// Builds the signature HarmonyOS mirrored launcher-style video/page sink
/// transition ported from `Index.ets` (`videoBgSink` + `springMotion(0.35, 0.99)`).
///
/// - **Background page** (`secondaryAnimation`): sinks smoothly by 6% scale
///   (`1.0 -> 0.94`) with a subtle theme-aware scrim (`0.10` light / `0.24` dark)
///   and soft rounded corners during flight so edges feel like a floating
///   launcher layer rather than a hard rectangular clip.
/// - **Foreground page** (`animation`): expands from a compact card-like origin
///   (`scale 0.92 -> 1.0`, `cornerRadius 24 -> 0`) on the exact critically
///   damped spring curve (`response: 0.35, dampingFraction: 0.99`), with a crisp
///   early fade-in (`Interval(0.0, 0.42, curve: Curves.easeOut)`).
Widget buildHarmonySinkTransition({
  required BuildContext context,
  required Animation<double> animation,
  required Animation<double> secondaryAnimation,
  required Widget child,
  Rect? sourceRect,
}) {
  if (HarmonyMotionTokens.isReduced(context)) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    );
  }

  final isDark = Theme.of(context).brightness == Brightness.dark;
  final springCurve = HarmonyMotionTokens.launcherHeroCurve;
  final primaryProgress = CurvedAnimation(
    parent: animation,
    curve: springCurve,
    reverseCurve: springCurve.flipped,
  );
  final secondaryProgress = CurvedAnimation(
    parent: secondaryAnimation,
    curve: springCurve,
    reverseCurve: springCurve.flipped,
  );
  final fadeProgress = CurvedAnimation(
    parent: animation,
    curve: const Interval(0.0, 0.42, curve: Curves.easeOut),
    reverseCurve: const Interval(0.58, 1.0, curve: Curves.easeIn),
  );

  final screenSize = MediaQuery.sizeOf(context);
  final Alignment? originAlignment;
  if (sourceRect != null && screenSize.width > 0.0 && screenSize.height > 0.0) {
    final cx = (sourceRect.center.dx / screenSize.width) * 2.0 - 1.0;
    final cy = (sourceRect.center.dy / screenSize.height) * 2.0 - 1.0;
    originAlignment = Alignment(cx.clamp(-1.0, 1.0), cy.clamp(-1.0, 1.0));
  } else {
    originAlignment = null;
  }

  return AnimatedBuilder(
    animation: Listenable.merge(<Listenable>[
      primaryProgress,
      secondaryProgress,
      fadeProgress,
    ]),
    builder: (BuildContext ctx, Widget? innerChild) {
      final enterT = primaryProgress.value.clamp(0.0, 1.0);
      final sinkT = secondaryProgress.value.clamp(0.0, 1.0);
      final fadeT = fadeProgress.value.clamp(0.0, 1.0);

      Widget current = innerChild!;

      // Foreground entrance expansion (card-to-page feel)
      if (enterT < 0.999) {
        final startScale = sourceRect != null && screenSize.width > 0.0
            ? (sourceRect.width / screenSize.width).clamp(0.45, 0.92)
            : 0.92;
        final enterScale = startScale + (1.0 - startScale) * enterT;
        final enterRadius = 24.0 * (1.0 - enterT);
        final translateY = originAlignment == null
            ? 18.0 * (1.0 - enterT)
            : 0.0;

        current = ClipRRect(
          borderRadius: BorderRadius.circular(enterRadius),
          child: current,
        );
        current = Transform.translate(
          offset: Offset(0.0, translateY),
          child: Transform.scale(
            scale: enterScale,
            alignment: originAlignment ?? Alignment.center,
            child: Opacity(opacity: fadeT, child: current),
          ),
        );
      }

      // Background launcher sink when another route pushes on top
      if (sinkT > 0.001) {
        final sinkScale = 1.0 - sinkT * HarmonyMotionTokens.sinkScaleDelta;
        final scrimAlpha =
            sinkT *
            (isDark
                ? HarmonyMotionTokens.sinkScrimOpacityDark
                : HarmonyMotionTokens.sinkScrimOpacityLight);
        final sinkRadius = 18.0 * sinkT;

        current = Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            Transform.scale(
              scale: sinkScale,
              alignment: Alignment.center,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(sinkRadius),
                child: current,
              ),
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
      }

      return current;
    },
    child: child,
  );
}

/// Standalone [GetPageRoute] implementing HarmonyOS's launcher-style sink
/// transition (`wholeCardExpand: 420ms`, `popDuration: 460ms`).
///
/// Extends [GetPageRoute] (rather than [PageRouteBuilder]) so upstream PiliPlus
/// widgets that rely on `Get.routing.route as GetPageRoute` (e.g.
/// `RouteAwareMixin` and `PlPlayerController` route checks) and GetX's
/// `PageRouteReportMixin` lifecycle tracking work seamlessly.
///
/// When [onSinkProgress] is provided and this route sits directly above the
/// root `'/'` shell (`HarmonyMainShell`), [HarmonySinkPageRoute] drives
/// [onSinkProgress] directly from its own critically-damped spring animation
/// and returns `false` from [canTransitionFrom] for `'/'`. This prevents
/// `GetPageRoute`'s `secondaryAnimation` (e.g. `CupertinoPageTransition`
/// horizontal slide or `HarmonySinkPageTransitionsBuilder` secondary sink)
/// from double-animating `HarmonyMainShell` while preserving normal secondary
/// transitions for non-root pages.
class HarmonySinkPageRoute<T> extends GetPageRoute<T> {
  HarmonySinkPageRoute({
    required this.builder,
    super.settings,
    this.sourceRect,
    this.onSinkProgress,
    Duration? transitionDuration,
    Duration? reverseTransitionDuration,
    this._opaque = true,
    super.maintainState = true,
    this._fullscreenDialog = false,
  }) : _transitionDuration =
           transitionDuration ?? HarmonyCardHeroMotion.standard.wholeCardExpand,
       _reverseTransitionDuration =
           reverseTransitionDuration ??
           HarmonyCardHeroMotion.standard.popDuration,
       super(routeName: settings?.name);

  final WidgetBuilder builder;
  final Rect? sourceRect;
  final Duration _transitionDuration;
  final Duration _reverseTransitionDuration;
  final bool _opaque;
  final bool _fullscreenDialog;

  /// Optional callback notified with the curved `[0.0, 1.0]` background sink
  /// progress while this route is pushed directly above `'/'`.
  final ValueChanged<double>? onSinkProgress;

  static HarmonySinkPageRoute<dynamic>? _activeSinkRoute;
  bool _isAboveRoot = false;

  @override
  bool get opaque => _opaque;

  @override
  bool get fullscreenDialog => _fullscreenDialog;

  @override
  Duration get transitionDuration => _transitionDuration;

  @override
  Duration get reverseTransitionDuration => _reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => null;

  @override
  Widget buildContent(BuildContext context) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return buildHarmonySinkTransition(
      context: context,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
      sourceRect: sourceRect,
    );
  }

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) {
    if (onSinkProgress != null && previousRoute.settings.name == '/') {
      return false;
    }
    return super.canTransitionFrom(previousRoute);
  }

  @override
  void install() {
    super.install();
    if (onSinkProgress != null) {
      animation?.addListener(_notifySinkProgress);
    }
  }

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    super.didChangePrevious(previousRoute);
    final wasAboveRoot = _isAboveRoot;
    _isAboveRoot = previousRoute?.settings.name == '/';
    if (_isAboveRoot) {
      _notifySinkProgress();
    } else if (wasAboveRoot && identical(_activeSinkRoute, this)) {
      _activeSinkRoute = null;
      onSinkProgress?.call(0.0);
    }
  }

  void _notifySinkProgress() {
    final callback = onSinkProgress;
    if (callback == null || !_isAboveRoot) {
      return;
    }
    final anim = animation;
    if (anim == null) {
      return;
    }
    if (HarmonyMotionTokens.isReduced(navigator?.context)) {
      if (identical(_activeSinkRoute, this)) {
        _activeSinkRoute = null;
        callback(0.0);
      }
      return;
    }
    final raw = anim.value.clamp(0.0, 1.0);
    final curve = anim.status == AnimationStatus.reverse
        ? HarmonyMotionTokens.launcherHeroCurve.flipped
        : HarmonyMotionTokens.launcherHeroCurve;
    final curved = curve.transform(raw).clamp(0.0, 1.0);
    if (curved > 0.0) {
      _activeSinkRoute = this;
      callback(curved);
    } else if (identical(_activeSinkRoute, this)) {
      _activeSinkRoute = null;
      callback(0.0);
    }
  }

  @override
  void dispose() {
    animation?.removeListener(_notifySinkProgress);
    if (identical(_activeSinkRoute, this)) {
      _activeSinkRoute = null;
      onSinkProgress?.call(0.0);
    }
    super.dispose();
  }
}

/// Reusable [RouteTransitionsBuilder] adapter for [PageRouteBuilder] or
/// custom navigator transitions.
RouteTransitionsBuilder harmonySinkTransitionsBuilder({Rect? sourceRect}) {
  return (
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => buildHarmonySinkTransition(
    context: context,
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    child: child,
    sourceRect: sourceRect,
  );
}

/// Material [PageTransitionsBuilder] backing `HarmonyTheme.apply`'s
/// `pageTransitionsTheme`.
class HarmonySinkPageTransitionsBuilder extends PageTransitionsBuilder {
  const HarmonySinkPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return buildHarmonySinkTransition(
      context: context,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

/// Reusable tactile press micro-interaction matching `biliharmony`'s ArkUI
/// `stateStyles({ pressed: scale + opacity })` with `120ms` `Curve.Friction`.
class HarmonyPressable extends StatefulWidget {
  const HarmonyPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = HarmonyMotionTokens.pressScaleCard,
    this.pressedOpacity = HarmonyMotionTokens.pressOpacity,
    this.behavior = HitTestBehavior.opaque,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final double pressedOpacity;
  final HitTestBehavior behavior;
  final String? semanticLabel;

  @override
  State<HarmonyPressable> createState() => _HarmonyPressableState();
}

class _HarmonyPressableState extends State<HarmonyPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = HarmonyMotionTokens.isReduced(context);
    final duration = HarmonyMotionTokens.duration(
      HarmonyMotionTokens.feedback,
      reduced: reduced,
    );
    final curve = HarmonyMotionTokens.pressCurve(reduced: reduced);
    final targetScale = _pressed
        ? HarmonyMotionTokens.pressScale(widget.pressedScale, reduced: reduced)
        : 1.0;
    final targetOpacity = _pressed ? widget.pressedOpacity : 1.0;

    Widget content = AnimatedScale(
      scale: targetScale,
      duration: duration,
      curve: curve,
      child: AnimatedOpacity(
        opacity: targetOpacity,
        duration: duration,
        curve: curve,
        child: widget.child,
      ),
    );

    if (widget.onTap != null || widget.onLongPress != null) {
      content = GestureDetector(
        behavior: widget.behavior,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: content,
      );
    }

    if (widget.semanticLabel != null) {
      content = Semantics(
        button: widget.onTap != null,
        label: widget.semanticLabel,
        child: content,
      );
    }

    return content;
  }
}
