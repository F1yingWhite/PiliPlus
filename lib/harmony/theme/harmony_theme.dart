import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// ThemeExtension exposing HarmonyOS 7 Luminous HDS surface & typography tokens
/// via `Theme.of(context).extension<HarmonyThemeExtension>()`.
@immutable
class HarmonyThemeExtension extends ThemeExtension<HarmonyThemeExtension> {
  const HarmonyThemeExtension({
    required this.isDark,
    required this.glassEnabled,
    required this.accent,
    required this.pageBg,
    required this.cardBg,
    required this.elevatedBg,
    required this.insetBg,
    required this.cardBorder,
    required this.glassBg,
    required this.glassBorder,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMetadata,
    required this.textMuted,
  });

  factory HarmonyThemeExtension.from({
    required bool isDark,
    required Color accent,
    bool glassEnabled = true,
  }) {
    return HarmonyThemeExtension(
      isDark: isDark,
      glassEnabled: glassEnabled,
      accent: accent,
      pageBg: HarmonySurfaceTokens.pageBg(isDark),
      cardBg: HarmonySurfaceTokens.cardBg(isDark),
      elevatedBg: HarmonySurfaceTokens.elevatedBg(isDark),
      insetBg: HarmonySurfaceTokens.insetBg(isDark),
      cardBorder: HarmonySurfaceTokens.cardBorder(isDark),
      glassBg: HarmonySurfaceTokens.glassBg(isDark),
      glassBorder: HarmonySurfaceTokens.glassBorder(isDark),
      divider: HarmonySurfaceTokens.divider(isDark),
      textPrimary: HarmonyTypographyTokens.primary(isDark),
      textSecondary: HarmonyTypographyTokens.secondary(isDark),
      textMetadata: HarmonyTypographyTokens.metadata(isDark),
      textMuted: HarmonyTypographyTokens.muted(isDark),
    );
  }

  final bool isDark;
  final bool glassEnabled;
  final Color accent;
  final Color pageBg;
  final Color cardBg;
  final Color elevatedBg;
  final Color insetBg;
  final Color cardBorder;
  final Color glassBg;
  final Color glassBorder;
  final Color divider;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMetadata;
  final Color textMuted;

  @override
  HarmonyThemeExtension copyWith({
    bool? isDark,
    bool? glassEnabled,
    Color? accent,
    Color? pageBg,
    Color? cardBg,
    Color? elevatedBg,
    Color? insetBg,
    Color? cardBorder,
    Color? glassBg,
    Color? glassBorder,
    Color? divider,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMetadata,
    Color? textMuted,
  }) {
    return HarmonyThemeExtension(
      isDark: isDark ?? this.isDark,
      glassEnabled: glassEnabled ?? this.glassEnabled,
      accent: accent ?? this.accent,
      pageBg: pageBg ?? this.pageBg,
      cardBg: cardBg ?? this.cardBg,
      elevatedBg: elevatedBg ?? this.elevatedBg,
      insetBg: insetBg ?? this.insetBg,
      cardBorder: cardBorder ?? this.cardBorder,
      glassBg: glassBg ?? this.glassBg,
      glassBorder: glassBorder ?? this.glassBorder,
      divider: divider ?? this.divider,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMetadata: textMetadata ?? this.textMetadata,
      textMuted: textMuted ?? this.textMuted,
    );
  }

  @override
  HarmonyThemeExtension lerp(
    covariant ThemeExtension<HarmonyThemeExtension>? other,
    double t,
  ) {
    if (other is! HarmonyThemeExtension) {
      return this;
    }
    return HarmonyThemeExtension(
      isDark: t < 0.5 ? isDark : other.isDark,
      glassEnabled: t < 0.5 ? glassEnabled : other.glassEnabled,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      pageBg: Color.lerp(pageBg, other.pageBg, t) ?? pageBg,
      cardBg: Color.lerp(cardBg, other.cardBg, t) ?? cardBg,
      elevatedBg: Color.lerp(elevatedBg, other.elevatedBg, t) ?? elevatedBg,
      insetBg: Color.lerp(insetBg, other.insetBg, t) ?? insetBg,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t) ?? cardBorder,
      glassBg: Color.lerp(glassBg, other.glassBg, t) ?? glassBg,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t) ?? glassBorder,
      divider: Color.lerp(divider, other.divider, t) ?? divider,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textMetadata:
          Color.lerp(textMetadata, other.textMetadata, t) ?? textMetadata,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
    );
  }
}

/// Builds our authentic HarmonyOS 7 Luminous HDS x Editorial Depth [ThemeData]
/// on top of PiliPlus's resolved [ThemeData].
abstract final class HarmonyTheme {
  /// Transforms [base] into the HarmonyOS theme while respecting the user's
  /// brightness and selected accent color.
  static ThemeData apply(
    ThemeData base, {
    Color? accentColor,
    bool glassEnabled = true,
  }) {
    final isDark = base.brightness == Brightness.dark;
    final accent = accentColor ?? base.colorScheme.primary;
    final pageBg = HarmonySurfaceTokens.pageBg(isDark);
    final cardBg = HarmonySurfaceTokens.cardBg(isDark);
    final elevatedBg = HarmonySurfaceTokens.elevatedBg(isDark);
    final insetBg = HarmonySurfaceTokens.insetBg(isDark);
    final cardBorder = HarmonySurfaceTokens.cardBorder(isDark);
    final dividerColor = HarmonySurfaceTokens.divider(isDark);
    final sheetBg = HarmonySurfaceTokens.sheetBg(isDark, glassOn: glassEnabled);

    final textPrimary = HarmonyTypographyTokens.primary(isDark);
    final textSecondary = HarmonyTypographyTokens.secondary(isDark);
    final textMetadata = HarmonyTypographyTokens.metadata(isDark);

    final harmonizedScheme = base.colorScheme.copyWith(
      primary: accent,
      onPrimary: HarmonyColorUtil.onAccent(accent),
      error: HarmonyColorUtil.danger,
      surface: pageBg,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      outline: textMetadata,
      outlineVariant: dividerColor,
      surfaceContainerLowest: pageBg,
      surfaceContainerLow: cardBg,
      surfaceContainer: cardBg,
      surfaceContainerHigh: elevatedBg,
      surfaceContainerHighest: insetBg,
      surfaceTint: Colors.transparent,
    );

    final existingExtensions = Map<Object, ThemeExtension<dynamic>>.of(
      base.extensions,
    );
    existingExtensions[HarmonyThemeExtension] = HarmonyThemeExtension.from(
      isDark: isDark,
      accent: accent,
      glassEnabled: glassEnabled,
    );

    const sinkBuilder = HarmonySinkPageTransitionsBuilder();

    return base.copyWith(
      colorScheme: harmonizedScheme,
      scaffoldBackgroundColor: pageBg,
      canvasColor: pageBg,
      cardColor: cardBg,
      dividerColor: dividerColor,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: HarmonySurfaceTokens.accentTint(accent, isDark),
      extensions: existingExtensions.values,
      appBarTheme: base.appBarTheme.copyWith(
        elevation: 0.0,
        scrolledUnderElevation: 0.0,
        backgroundColor: pageBg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: textPrimary,
        titleTextStyle: TextStyle(
          fontSize: HarmonyTypographyTokens.title,
          height: HarmonyTypographyTokens.titleHeightRatio,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        dividerHeight: 0.0,
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        indicatorColor: accent,
        indicatorSize: TabBarIndicatorSize.label,
        labelColor: textPrimary,
        unselectedLabelColor: textMetadata,
        labelStyle: TextStyle(
          fontSize: HarmonyTypographyTokens.body,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: HarmonyTypographyTokens.label,
          fontWeight: FontWeight.w500,
          color: textMetadata,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardBg,
        elevation: 0.0,
        margin: EdgeInsets.zero,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusCard),
          ),
          side: BorderSide(color: cardBorder, width: 0.75),
        ),
      ),
      dialogTheme: base.dialogTheme.copyWith(
        backgroundColor: elevatedBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusGroup),
          ),
          side: BorderSide(color: cardBorder, width: 0.75),
        ),
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: sheetBg,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(HarmonySurfaceTokens.radiusGroup),
          ),
        ),
      ),
      navigationBarTheme: base.navigationBarTheme.copyWith(
        backgroundColor: HarmonySurfaceTokens.glassBg(isDark),
        surfaceTintColor: Colors.transparent,
        indicatorColor: HarmonySurfaceTokens.accentTint(accent, isDark),
      ),
      dividerTheme: DividerThemeData(
        color: dividerColor,
        thickness: 0.5,
        space: 0.5,
      ),
      listTileTheme: base.listTileTheme.copyWith(
        minTileHeight: HarmonySurfaceTokens.rowHeight,
        iconColor: textSecondary,
        textColor: textPrimary,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: sinkBuilder,
          TargetPlatform.iOS: sinkBuilder,
          TargetPlatform.linux: sinkBuilder,
          TargetPlatform.macOS: sinkBuilder,
          TargetPlatform.windows: sinkBuilder,
          TargetPlatform.fuchsia: sinkBuilder,
        },
      ),
    );
  }

  /// Resolves the attached [HarmonyThemeExtension], falling back cleanly if
  /// called inside a subtree without [HarmonyTheme.apply].
  static HarmonyThemeExtension of(BuildContext context) {
    final theme = Theme.of(context);
    final ext = theme.extension<HarmonyThemeExtension>();
    if (ext != null) {
      return ext;
    }
    return HarmonyThemeExtension.from(
      isDark: theme.brightness == Brightness.dark,
      accent: theme.colorScheme.primary,
    );
  }
}
