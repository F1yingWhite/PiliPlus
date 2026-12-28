import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:material_ui/material_ui.dart';

/// Material You style tonal palette ported directly from `biliharmony` `ColorUtil.ets`.
@immutable
class HarmonyTonalPalette {
  const HarmonyTonalPalette({
    required this.primary,
    required this.onPrimary,
    required this.surface,
    required this.surfaceAlt,
    required this.background,
    required this.onSurface,
    required this.onSurfaceSub,
    required this.line,
    required this.coverTint,
  });

  final Color primary;
  final Color onPrimary;
  final Color surface;
  final Color surfaceAlt;
  final Color background;
  final Color onSurface;
  final Color onSurfaceSub;
  final Color line;
  final Color coverTint;
}

/// Color utilities ported from `biliharmony` (`ColorUtil.ets` & `AppTheme.ets`).
abstract final class HarmonyColorUtil {
  /// Default Bilibili brand pink (`Constants.brandPink`).
  static const Color brandPink = Color(0xFFFB7299);

  /// Unified destructive/danger red (`AppTheme.DANGER`).
  static const Color danger = Color(0xFFFB4A4A);

  /// Preset user-selectable accent colors (`AppTheme.PRESET_COLORS`).
  static const List<Color> presetColors = <Color>[
    Color(0xFFFB7299),
    Color(0xFF008AC5),
    Color(0xFF43A047),
    Color(0xFFFF8F00),
    Color(0xFF8E24AA),
    Color(0xFFE53935),
    Color(0xFF00897B),
    Color(0xFFFFCC00),
  ];

  /// Perceived luminance in `[0, 1]` matching `ColorUtil.luminance`.
  static double perceivedLuminance(Color color) {
    final r = (color.r * 255.0).round();
    final g = (color.g * 255.0).round();
    final b = (color.b * 255.0).round();
    return (0.299 * r + 0.587 * g + 0.114 * b) / 255.0;
  }

  /// True if [color] is perceptually dark (`luminance < 0.5`).
  static bool isDarkColor(Color color) => perceivedLuminance(color) < 0.5;

  /// WCAG contrast-checked foreground color (`#FFFFFF` or `#000000`) on an
  /// opaque accent surface (ported from `AppTheme.onAccent`).
  static Color onAccent(Color color) {
    double linearize(double channel) {
      return channel <= 0.04045
          ? channel / 12.92
          : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
    }

    final relLuminance =
        0.2126 * linearize(color.r) +
        0.7152 * linearize(color.g) +
        0.0722 * linearize(color.b);
    final whiteContrast = 1.05 / (relLuminance + 0.05);
    final blackContrast = (relLuminance + 0.05) / 0.05;
    return whiteContrast >= blackContrast
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF000000);
  }

  /// Mixes [color] toward pure white by [amount] in `[0, 1]`.
  static Color mixWithWhite(Color color, double amount) {
    final clamped = amount.clamp(0.0, 1.0);
    return Color.lerp(color, const Color(0xFFFFFFFF), clamped)!;
  }

  /// Mixes [color] toward pure black by [amount] in `[0, 1]`.
  static Color mixWithBlack(Color color, double amount) {
    final clamped = amount.clamp(0.0, 1.0);
    return Color.lerp(color, const Color(0xFF000000), clamped)!;
  }

  /// Adjusts HSL saturation of [color] to [saturation] in `[0, 1]`.
  static Color withSaturation(Color color, double saturation) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withSaturation(saturation.clamp(0.0, 1.0)).toColor();
  }

  /// Applies an 8-bit alpha channel (`0x00..0xFF`) to [color].
  static Color withByteAlpha(Color color, int alphaByte) {
    return color.withAlpha(alphaByte.clamp(0, 255));
  }

  /// Generates the Material You style tonal palette matching `ColorUtil.tonalPalette`.
  static HarmonyTonalPalette tonalPalette(Color seed, {required bool isDark}) {
    final maxC = math.max(seed.r, math.max(seed.g, seed.b));
    final minC = math.min(seed.r, math.min(seed.g, seed.b));
    final saturated = maxC - minC;
    final vivid = saturated < 0.25 ? withSaturation(seed, 0.6) : seed;
    final lumi = perceivedLuminance(seed);
    final onPrimary = onAccent(vivid);

    if (isDark) {
      final primary = lumi < 0.3 ? mixWithWhite(vivid, 0.2) : vivid;
      final surface = mixWithBlack(seed, 0.88);
      return HarmonyTonalPalette(
        primary: primary,
        onPrimary: onPrimary,
        surface: surface,
        surfaceAlt: mixWithBlack(seed, 0.80),
        background: mixWithBlack(seed, 0.95),
        onSurface: mixWithWhite(seed, 0.90),
        onSurfaceSub: mixWithWhite(seed, 0.55),
        line: mixWithWhite(surface, 0.12),
        coverTint: mixWithBlack(seed, 0.75),
      );
    }

    final surface = mixWithWhite(seed, 0.94);
    return HarmonyTonalPalette(
      primary: vivid,
      onPrimary: onPrimary,
      surface: surface,
      surfaceAlt: mixWithWhite(seed, 0.86),
      background: mixWithWhite(seed, 0.97),
      onSurface: mixWithBlack(seed, 0.85),
      onSurfaceSub: mixWithBlack(seed, 0.45),
      line: mixWithBlack(surface, 0.12),
      coverTint: mixWithWhite(seed, 0.82),
    );
  }
}

/// HarmonyOS 7 Luminous HDS x Editorial Depth surface tokens.
///
/// Exact values ported from `SurfaceTokens.ets`, `HmDesign.ets`, `AppTheme.ets`,
/// `GlassHeaderBar.ets`, and `ImmersiveSurfaces.ets`.
abstract final class HarmonySurfaceTokens {
  // Corner radii (vp == Flutter logical px)
  static const double radiusCard = 14.0;
  static const double radiusDynamicCard = 18.0;
  static const double radiusGroup = 20.0;
  static const double radiusControl = 12.0;
  static const double radiusChip = 10.0;
  static const double radiusPill = 999.0;

  // Press micro-interaction tokens
  static const double pressScaleValue = 0.975;
  static const double pressOpacity = 0.92;

  // List & page rhythm (`HmDesign.ets`)
  static const double rowHeight = 56.0;
  static const double pagePadding = 16.0;

  // Liquid glass blur sigmas (ArkUI `backgroundEffect.radius` mapped to Gaussian sigma)
  static const double glassCapsuleClearBlurSigma = 18.0;
  static const double glassCapsuleBlurSigma = 12.0;
  static const double edgeMaskBlurSigma = 24.0;
  static const double dockBlurSigma = 20.0;

  /// Page canvas background: light cool gray `#F2F4F7`, OLED pure black `#000000`
  /// (or deep media charcoal `#08090C` when [media] is true).
  static Color pageBg(bool isDark, {bool media = false}) {
    if (isDark) {
      return media ? const Color(0xFF08090C) : const Color(0xFF000000);
    }
    return const Color(0xFFF2F4F7);
  }

  /// Elevated card surface (`#16171B` dark, `#FFFFFF` light).
  static Color cardBg(bool isDark) =>
      isDark ? const Color(0xFF16171B) : const Color(0xFFFFFFFF);

  /// Secondary elevated surface for dialogs/popovers (`#1E2026` dark, `#FFFFFF` light).
  static Color elevatedBg(bool isDark) =>
      isDark ? const Color(0xFF1E2026) : const Color(0xFFFFFFFF);

  /// Inset fill for chips, segmented tracks, and secondary buttons (`#24262D` / `#EEF1F6`).
  static Color insetBg(bool isDark) =>
      isDark ? const Color(0xFF24262D) : const Color(0xFFEEF1F6);

  /// Hairline card stroke (`#14FFFFFF` dark, `#0D0F172A` light).
  static Color cardBorder(bool isDark) =>
      isDark ? const Color(0x14FFFFFF) : const Color(0x0D0F172A);

  /// Floating glass surface fill (`#D916171B` dark, `#EBFFFFFF` light).
  static Color glassBg(bool isDark) =>
      isDark ? const Color(0xD916171B) : const Color(0xEBFFFFFF);

  /// Floating glass specular hairline border (`#1FFFFFFF` dark, `#40FFFFFF` light).
  static Color glassBorder(bool isDark) =>
      isDark ? const Color(0x1FFFFFFF) : const Color(0x40FFFFFF);

  /// Frosted capsule translucent tint matching `GlassCapsuleSurface` in `ImmersiveSurfaces.ets`.
  static Color glassCapsuleTint(bool isDark, {bool clearSurface = true}) {
    if (clearSurface) {
      return isDark ? const Color(0x42161B26) : const Color(0x3CFFFFFF);
    }
    return isDark ? const Color(0x58161A24) : const Color(0x52FFFFFF);
  }

  /// Top specular sheen gradient overlaid on frosted glass capsules and floating dock.
  static List<Color> glassTopHighlightColors(
    bool isDark, {
    bool isDock = false,
  }) {
    if (isDark) {
      return <Color>[
        isDock ? const Color(0x16FFFFFF) : const Color(0x18FFFFFF),
        const Color(0x00FFFFFF),
      ];
    }
    return const <Color>[Color(0x38FFFFFF), Color(0x00FFFFFF)];
  }

  static const List<double> glassTopHighlightStops = <double>[0.0, 0.45];

  /// Float overlay background (`AppTheme.floatBg`).
  static Color floatBg(bool isDark, {bool glassOn = true}) {
    if (glassOn) {
      return isDark ? const Color(0x8A202123) : const Color(0x8AFFFFFF);
    }
    return isDark ? const Color(0xF5141418) : const Color(0xF5FFFFFF);
  }

  /// Bottom sheet background (`AppTheme.sheetBg`).
  static Color sheetBg(bool isDark, {bool glassOn = true}) {
    if (glassOn) {
      return isDark ? const Color(0xE62A2C31) : const Color(0xE6FFFFFF);
    }
    return isDark ? const Color(0xF5141418) : const Color(0xF5FFFFFF);
  }

  /// Hairline editorial divider (`#16FFFFFF` dark, `#100F172A` light).
  static Color divider(bool isDark) =>
      isDark ? const Color(0x16FFFFFF) : const Color(0x100F172A);

  /// Accent soft tint (`15%` = `0x26` dark, `10%` = `0x1A` light).
  static Color accentTint(Color accent, bool isDark) =>
      HarmonyColorUtil.withByteAlpha(accent, isDark ? 0x26 : 0x1A);

  /// Accent hairline border (`30%` = `0x4D` dark, `20%` = `0x33` light).
  static Color accentBorder(Color accent, bool isDark) =>
      HarmonyColorUtil.withByteAlpha(accent, isDark ? 0x4D : 0x33);

  /// Badge / tag surface color (`#99000000` over media, otherwise `insetBg`).
  static Color badgeBg(bool isDark, {bool onMedia = false}) =>
      onMedia ? const Color(0x99000000) : insetBg(isDark);

  /// Badge / tag text color.
  static Color badgeText(bool isDark, {bool onMedia = false}) {
    if (onMedia) {
      return const Color(0xFFFFFFFF);
    }
    return isDark ? const Color(0xFFD1D7E2) : const Color(0xFF475569);
  }

  /// Skeleton placeholder fills (`SurfaceTokens.skeletonBase` / `skeletonMedia`).
  static Color skeletonBase(bool isDark) =>
      isDark ? const Color(0xFF262932) : const Color(0xFFE5E9F0);

  static Color skeletonMedia(bool isDark) =>
      isDark ? const Color(0xFF20232B) : const Color(0xFFDFE4EC);

  /// Card elevation shadow (`SurfaceTokens.cardShadow` / `HmDesign.cardShadow`).
  static List<BoxShadow> cardShadow(bool isDark) {
    if (isDark) {
      return const <BoxShadow>[
        BoxShadow(
          blurRadius: 10.0,
          color: Color(0x40000000),
          offset: Offset(0.0, 3.0),
        ),
      ];
    }
    return const <BoxShadow>[
      BoxShadow(
        blurRadius: 14.0,
        color: Color(0x140F172A),
        offset: Offset(0.0, 4.0),
      ),
    ];
  }

  /// Floating bar / capsule / dock shadow (`SurfaceTokens.floatingShadow`).
  static List<BoxShadow> floatingShadow(bool isDark) {
    if (isDark) {
      return const <BoxShadow>[
        BoxShadow(
          blurRadius: 18.0,
          color: Color(0x66000000),
          offset: Offset(0.0, 6.0),
        ),
      ];
    }
    return const <BoxShadow>[
      BoxShadow(
        blurRadius: 18.0,
        color: Color(0x1A0F172A),
        offset: Offset(0.0, 6.0),
      ),
    ];
  }

  /// Bottom cover gradient scrim colors (`SurfaceTokens.coverScrimColors`).
  static List<Color> coverScrimColors({bool strong = false}) {
    if (strong) {
      return const <Color>[
        Color(0x00000000),
        Color(0x4D000000),
        Color(0xB8000000),
      ];
    }
    return const <Color>[
      Color(0x00000000),
      Color(0x33000000),
      Color(0x99000000),
    ];
  }

  static List<double> coverScrimStops({bool strong = false}) =>
      strong ? const <double>[0.0, 0.45, 1.0] : const <double>[0.0, 0.48, 1.0];

  /// Top protective mist gradient colors (`HeaderBackdrop.topMistColors`).
  static List<Color> topMistColors(bool isDark, {bool glassOn = true}) {
    if (glassOn) {
      return isDark
          ? const <Color>[
              Color(0xA60B0E14),
              Color(0x5E0B0E14),
              Color(0x1F0B0E14),
              Color(0x000B0E14),
            ]
          : const <Color>[
              Color(0xA6F2F4F7),
              Color(0x5EF2F4F7),
              Color(0x1FF2F4F7),
              Color(0x00F2F4F7),
            ];
    }
    return isDark
        ? const <Color>[
            Color(0xF2000000),
            Color(0xD9000000),
            Color(0x73000000),
            Color(0x00000000),
          ]
        : const <Color>[
            Color(0xF2F2F4F7),
            Color(0xD9F2F4F7),
            Color(0x73F2F4F7),
            Color(0x00F2F4F7),
          ];
  }

  static List<double> topMistStops({bool glassOn = true}) => glassOn
      ? const <double>[0.0, 0.42, 0.74, 1.0]
      : const <double>[0.0, 0.58, 0.84, 1.0];
}

/// Global responsive layout tokens ported from `LayoutTokens.ets` and `Index.ets`.
abstract final class HarmonyLayoutTokens {
  static const double cardRadius = 14.0;
  static const double cardMetaHeight = 44.0;
  static const double cardMetaFontSize = 12.0;
  static const double cardControlSize = 44.0;
  static const double phonePadding = 10.0;
  static const double widePadding = 18.0;
  static const double readingMaxWidth = 760.0;
  static const double pageMaxWidth = 960.0;
  static const double feedMaxWidth = 1180.0;
  static const double feedGap = 7.0;

  // Floating dock & header geometry (`Index.ets` & `GlassHeaderBar.ets`)
  static const double dockBarHeight = 56.0;
  static const double dockMaxWidth = 280.0;
  static const double dockHorizontalMargin = 32.0;
  static const double dockBottomMinMargin = 16.0;
  static const double headerClearBarHeight = 42.0;
  static const double headerCompactBarHeight = 35.0;

  /// Horizontal screen padding (`>= 600` -> `18`, otherwise `10`).
  static double horizontalPadding(double width) =>
      width >= 600.0 ? widePadding : phonePadding;

  /// Responsive feed column count matching `LayoutTokens.feedColumns`.
  static int feedColumns(double width) {
    if (width >= 1040.0) return 5;
    if (width >= 820.0) return 4;
    if (width >= 560.0) return 3;
    if (width < 360.0) return 1;
    return 2;
  }

  /// Responsive emote keyboard columns matching `LayoutTokens.emoteColumnsTemplate`.
  static int emoteColumns(double width) {
    if (width >= 720.0) return 9;
    if (width >= 600.0) return 7;
    return 5;
  }

  /// Compact centered floating dock width (`min(280, max(0, rowWidth - 32))`).
  static double dockBarWidth(double rowWidth) {
    final available = math.max(0.0, rowWidth - dockHorizontalMargin);
    return math.min(dockMaxWidth, available);
  }
}

/// Editorial typography scale and 4-tier contrast neutrals ported from `TypographyTokens.ets`.
abstract final class HarmonyTypographyTokens {
  static const double headline = 20.0;
  static const double title = 16.0;
  static const double body = 15.0;
  static const double label = 14.0;
  static const double caption = 12.0;
  static const double badge = 10.0;

  // Editorial line heights (absolute vp)
  static const double titleLineHeight = 23.0;
  static const double bodyLineHeight = 22.0;
  static const double labelLineHeight = 20.0;
  static const double captionLineHeight = 17.0;

  // Flutter `TextStyle.height` multipliers matching the exact vp line heights
  static const double titleHeightRatio = titleLineHeight / title;
  static const double bodyHeightRatio = bodyLineHeight / body;
  static const double labelHeightRatio = labelLineHeight / label;
  static const double captionHeightRatio = captionLineHeight / caption;

  /// Tabular numeric font features for counters, durations, and view counts.
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// Tier 1: Primary headlines and core body text.
  static Color primary(bool isDark) =>
      isDark ? const Color(0xFFF2F4F8) : const Color(0xFF0F172A);

  /// Tier 2: Secondary body, author names, subtitles.
  static Color secondary(bool isDark) =>
      isDark ? const Color(0xFFB4BCC8) : const Color(0xFF475569);

  /// Tier 3: Timestamps, view counts, metadata.
  static Color metadata(bool isDark) =>
      isDark ? const Color(0xFF8A94A6) : const Color(0xFF64748B);

  /// Tier 4: Weak hints, placeholders, footer copy.
  static Color muted(bool isDark) =>
      isDark ? const Color(0xFF646D7E) : const Color(0xFF94A3B8);

  /// High-contrast white over dark media scrims.
  static const Color onMedia = Color(0xFFFFFFFF);

  /// Secondary translucent white over dark media scrims.
  static const Color onMediaMuted = Color(0xCCFFFFFF);
}
