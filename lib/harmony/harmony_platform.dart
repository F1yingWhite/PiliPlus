import 'package:PiliPlus/harmony/harmony_platform_stub.dart'
    if (dart.library.io) 'package:PiliPlus/harmony/harmony_platform_io.dart'
    as platform_probe;
import 'package:flutter/foundation.dart'
    show ValueNotifier, defaultTargetPlatform, kIsWeb;

/// Platform detection and feature gate for the HarmonyOS UI/motion layer.
///
/// Safe to import and evaluate on Android, iOS, macOS, Windows, Linux, OHOS,
/// and Web without referencing OHOS-only SDK enum members.
///
/// Pass `--dart-define=FORCE_HARMONY_UI=true` to preview the HarmonyOS UI on
/// any platform during development or QA.
abstract final class HarmonyPlatform {
  /// Compile-time preview override (`--dart-define=FORCE_HARMONY_UI=true`).
  static const bool forceHarmonyUi = bool.fromEnvironment('FORCE_HARMONY_UI');

  /// Optional runtime override for widget tests or in-app preview toggles.
  static bool? debugOverride;

  /// Reactive liquid-glass toggle (mirrors `AppTheme.KEY_GLASS_ENABLED`, default `true`).
  static final ValueNotifier<bool> glassEnabled = ValueNotifier<bool>(true);

  /// Opt-in flag for native HarmonyOS 7 `HdsTabs` HCPP PlatformView glass.
  ///
  /// Defaults to `false`: verified on `flutter_ohos_350` + Mate 80 Pro Max
  /// emulator that enabling HCPP (`enable_ohos_hybrid_composition`) with
  /// multiple overlaid `PlatformView`s fails `SurfaceFrame::PerformSubmit` on
  /// the background Flutter surface (freezing the feed on skeleton & causing
  /// overlay ghosting). Keep Flutter's luminous frosted glass active instead.
  static final ValueNotifier<bool> useNativeHdsGlass = ValueNotifier<bool>(
    false,
  );

  /// Reactive reduce-motion toggle (mirrors `MotionTokens.KEY_REDUCE_MOTION`, default `false`).
  static final ValueNotifier<bool> reduceMotion = ValueNotifier<bool>(false);

  /// True only when running natively on HarmonyOS / OpenHarmony (`ohos`).
  static bool get isNativeOhos {
    if (kIsWeb) {
      return false;
    }
    return platform_probe.isOhosOperatingSystem() ||
        defaultTargetPlatform.name == 'ohos';
  }

  /// True when the HarmonyOS UI, motion, and Reply Share layer should activate.
  ///
  /// Always `false` on Android/iOS/Desktop/Web unless `FORCE_HARMONY_UI=true`
  /// or [debugOverride] is explicitly enabled.
  static bool get isHarmony {
    final override = debugOverride;
    if (override != null) {
      return override;
    }
    return forceHarmonyUi || isNativeOhos;
  }

  /// Convenience flag for checking whether liquid glass effects should render.
  static bool get isGlassActive => isHarmony && glassEnabled.value;
}
