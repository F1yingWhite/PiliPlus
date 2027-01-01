import 'dart:io' show Platform;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/font_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoThemeData;
import 'package:flutter/foundation.dart' show PlatformDispatcher;
import 'package:flutter/services.dart' show MethodChannel, SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

class ThemeExt extends ThemeExtension<ThemeExt> {
  final FontWeight bold;

  const ThemeExt({this.bold = .bold});

  @override
  ThemeExt copyWith({FontWeight? bold}) {
    return ThemeExt(bold: bold ?? this.bold);
  }

  @override
  ThemeExt lerp(ThemeExtension<ThemeExt>? other, double t) {
    if (other is! ThemeExt) return this;

    return ThemeExt(bold: bold);
  }
}

abstract final class ThemeUtils {
  static late ThemeData lightTheme;

  static late ThemeData darkTheme;

  static const MethodChannel _ohosDeviceChannel = MethodChannel(
    'com.piliplus.harmony/device',
  );
  static ThemeMode? _lastSyncedOhosMode;
  static ThemeMode _themeMode = ThemeMode.system;

  static ThemeMode get themeMode => _themeMode;

  static set themeMode(ThemeMode mode) {
    _themeMode = mode;
    if (PlatformUtils.isOhos && _lastSyncedOhosMode != mode) {
      _lastSyncedOhosMode = mode;
      _ohosDeviceChannel
          .invokeMethod<void>('setColorMode', <String, Object>{
            'mode': mode.name,
          })
          .catchError((_) {});
    }
  }

  static ThemeData get theme {
    if (themeMode == .dark ||
        (themeMode == .system &&
            PlatformDispatcher.instance.platformBrightness == .dark)) {
      return darkTheme;
    }
    return lightTheme;
  }

  static bool get isDarkMode => theme.isDark;

  static String themeUrl(bool isDark) =>
      'native.theme=${isDark ? 2 : 1}&night=${isDark ? 1 : 0}';

  static ThemeData getThemeData({
    required ColorScheme colorScheme,
    required bool isDynamic,
    bool isDark = false,
  }) {
    final fontWeight = Pref.appFontWeight;
    final customFont = FontUtils.fontFamily;
    // TODO: remove in next flutter stable
    // https://github.com/flutter/flutter/issues/196630
    // On iOS, leaving fontFamily null resolves Material 3's 'CupertinoSystemText',
    // which CoreText does not recognize and falls back through Helvetica per CJK
    // character (~138x slower TextPainter.layout() on iOS 27.2.1, causing 80-220ms
    // flushLayout() stalls during scrolling). Defaulting to 'PingFang SC' with
    // native CJK fallbacks avoids CoreText fallback while preserving iOS typography.
    final fontFamily = customFont ?? (Platform.isIOS ? 'PingFang SC' : null);
    final fontFamilyFallback = Platform.isIOS
        ? (customFont != null
              ? const [
                  'PingFang SC',
                  'PingFang TC',
                  'PingFang HK',
                  '.AppleSystemUIFont',
                ]
              : const ['PingFang TC', 'PingFang HK', '.AppleSystemUIFont'])
        : null;

    TextTheme? textTheme;
    if (fontWeight != .normal) {
      final textStyle = TextStyle(fontWeight: fontWeight);
      textTheme = TextTheme(
        displayLarge: textStyle,
        displayMedium: textStyle,
        displaySmall: textStyle,
        headlineLarge: textStyle,
        headlineMedium: textStyle,
        headlineSmall: textStyle,
        titleLarge: textStyle,
        titleMedium: textStyle,
        titleSmall: textStyle,
        bodyLarge: textStyle,
        bodyMedium: textStyle,
        bodySmall: textStyle,
        labelLarge: textStyle,
        labelMedium: textStyle,
        labelSmall: textStyle,
      );
    }

    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        elevation: 0,
        titleSpacing: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        backgroundColor: colorScheme.surface,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarContrastEnforced: false,
          statusBarBrightness: colorScheme.brightness,
          statusBarIconBrightness: colorScheme.brightness.reverse,
          systemNavigationBarIconBrightness: colorScheme.brightness.reverse,
        ),
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: fontWeight,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: colorScheme.onSurface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        surfaceTintColor: isDark ? colorScheme.surfaceContainerHighest : null,
      ),
      snackBarTheme: SnackBarThemeData(
        elevation: 20,
        actionTextColor: colorScheme.primary,
        closeIconColor: colorScheme.secondary,
        backgroundColor: colorScheme.secondaryContainer,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          fontWeight: fontWeight,
          color: colorScheme.onSecondaryContainer,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        surfaceTintColor: isDark ? colorScheme.surfaceContainerHighest : null,
      ),
      cardTheme: CardThemeData(
        elevation: 1,
        margin: EdgeInsets.zero,
        shadowColor: Colors.transparent,
        surfaceTintColor: isDark ? colorScheme.onSurfaceVariant : null,
      ),
      progressIndicatorTheme: isDark
          ? ProgressIndicatorThemeData(
              // ignore: deprecated_member_use
              year2023: false,
              refreshBackgroundColor: colorScheme.onInverseSurface,
            )
          // ignore: deprecated_member_use
          : const ProgressIndicatorThemeData(year2023: false),
      dialogTheme: DialogThemeData(
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: fontWeight,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: colorScheme.onSurface,
        ),
        backgroundColor: colorScheme.surface,
        barrierColor: Colors.black.withValues(alpha: isDark ? 0.62 : 0.48),
        clipBehavior: Clip.antiAlias,
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 420),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surface,
        modalBarrierColor: Colors.black.withValues(alpha: isDark ? 0.60 : 0.45),
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: Style.bottomSheetRadius,
        ),
      ),
      // ignore: deprecated_member_use
      sliderTheme: const SliderThemeData(year2023: false),
      tooltipTheme: TooltipThemeData(
        textStyle: TextStyle(
          fontSize: 14,
          color: Colors.white,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          fontWeight: fontWeight,
        ),
        decoration: const BoxDecoration(
          color: Color(0xE6616161), // Colors.grey[700]!.withValues(alpha: 0.9)
          borderRadius: BorderRadius.all(Radius.circular(4)),
        ),
      ),
      cupertinoOverrideTheme: CupertinoThemeData(
        selectionHandleColor: colorScheme.primary,
      ),
      switchTheme: const SwitchThemeData(
        padding: .zero,
        materialTapTargetSize: .shrinkWrap,
        thumbIcon: WidgetStateProperty<Icon?>.fromMap(
          <WidgetStatesConstraint, Icon?>{
            WidgetState.selected: Icon(Icons.done),
            WidgetState.any: null,
          },
        ),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        shape: Border(),
        collapsedShape: Border(),
      ),
      listTileTheme: const ListTileThemeData(controlAffinity: .leading),
      filledButtonTheme: const FilledButtonThemeData(
        style: ButtonStyle(
          shadowColor: WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        },
      ),
      extensions: [
        fontWeight == .normal ? const ThemeExt() : ThemeExt(bold: fontWeight),
      ],
    );
    if (isDark && Pref.isPureBlackTheme) {
      return darkenTheme(theme);
    }
    return theme;
  }

  static ThemeData darkenTheme(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final color = colorScheme.surfaceContainerHighest.darken(0.7);
    final elevatedSurface = colorScheme.surfaceContainerHigh.darken(0.55);
    final onSurfaceDark = colorScheme.onSurface.darken(0.15);
    final oledBorder = BorderSide(
      color: colorScheme.outlineVariant.withValues(alpha: 0.22),
      width: 0.6,
    );
    return theme.copyWith(
      canvasColor: Colors.black,
      scaffoldBackgroundColor: Colors.black,
      appBarTheme: theme.appBarTheme.copyWith(
        backgroundColor: Colors.black,
      ),
      cardTheme: theme.cardTheme.copyWith(
        color: colorScheme.surfaceContainer.darken(0.65),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.16),
            width: 0.5,
          ),
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        backgroundColor: elevatedSurface,
        barrierColor: Colors.black.withValues(alpha: 0.72),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(28)),
          side: oledBorder,
        ),
      ),
      bottomSheetTheme: theme.bottomSheetTheme.copyWith(
        backgroundColor: elevatedSurface,
        modalBarrierColor: Colors.black.withValues(alpha: 0.70),
        shape: RoundedRectangleBorder(
          borderRadius: Style.bottomSheetRadius,
          side: oledBorder,
        ),
      ),
      bottomNavigationBarTheme: theme.bottomNavigationBarTheme.copyWith(
        backgroundColor: color,
      ),
      navigationBarTheme: theme.navigationBarTheme.copyWith(
        backgroundColor: color,
      ),
      navigationRailTheme: theme.navigationRailTheme.copyWith(
        backgroundColor: Colors.black,
      ),
      popupMenuTheme: theme.popupMenuTheme.copyWith(
        color: elevatedSurface,
        shape: RoundedRectangleBorder(
          borderRadius: Style.mdRadius,
          side: oledBorder,
        ),
      ),
      snackBarTheme: theme.snackBarTheme.copyWith(
        backgroundColor: colorScheme.secondaryContainer.darken(),
        shape: RoundedRectangleBorder(
          borderRadius: Style.mdRadius,
          side: oledBorder,
        ),
      ),
      tooltipTheme: theme.tooltipTheme.copyWith(
        textStyle: theme.tooltipTheme.textStyle?.copyWith(
          color: onSurfaceDark,
        ),
        decoration: BoxDecoration(
          color: elevatedSurface,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
          border: Border.all(color: oledBorder.color, width: 0.6),
        ),
      ),
      drawerTheme: theme.drawerTheme.copyWith(
        backgroundColor: elevatedSurface,
      ),
      progressIndicatorTheme: theme.progressIndicatorTheme.copyWith(
        refreshBackgroundColor: elevatedSurface,
      ),
      colorScheme: colorScheme.copyWith(
        primary: colorScheme.primary.darken(0.1),
        onPrimary: colorScheme.onPrimary.darken(0.1),
        primaryContainer: colorScheme.primaryContainer.darken(0.1),
        onPrimaryContainer: colorScheme.onPrimaryContainer.darken(0.1),
        inversePrimary: colorScheme.inversePrimary.darken(0.1),
        secondary: colorScheme.secondary.darken(0.05),
        onSecondary: colorScheme.onSecondary.darken(0.05),
        secondaryContainer: colorScheme.secondaryContainer.darken(0.05),
        onSecondaryContainer: colorScheme.onSecondaryContainer.darken(0.05),
        error: colorScheme.error.darken(0.05),
        surface: Colors.black,
        onSurface: onSurfaceDark,
        surfaceTint: colorScheme.surfaceTint.darken(),
        inverseSurface: colorScheme.inverseSurface.darken(0.15),
        onInverseSurface: colorScheme.onInverseSurface.darken(0.22),
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: colorScheme.surfaceContainerLow.darken(0.65),
        surfaceContainer: colorScheme.surfaceContainer.darken(),
        surfaceContainerHigh: colorScheme.surfaceContainerHigh.darken(),
        surfaceContainerHighest: colorScheme.surfaceContainerHighest.darken(
          0.4,
        ),
      ),
    );
  }
}
