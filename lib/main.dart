import 'dart:async' show Timer, unawaited;
import 'dart:io';
import 'dart:math' as math;

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/back_detector.dart';
import 'package:PiliPlus/common/widgets/custom_toast.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/common/widgets/scale_app.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/theme/theme_color_type.dart';
import 'package:PiliPlus/pages/setting/pages/display_mode.dart'
    show DisplayModeHelper;
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/router/app_pages.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/services/logger.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/desktop/calc_window_position.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/extension/core_palettes_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/font_utils.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/ios/pip_helper.dart';
import 'package:PiliPlus/utils/json_file_handler.dart';
import 'package:PiliPlus/utils/max_screen_size.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:catcher_2/catcher_2.dart';
import 'package:collection/collection.dart';
import 'package:dynamic_color/dynamic_color.dart' show DynamicColorPlugin;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

WebViewEnvironment? webViewEnvironment;
bool _webViewEnvironmentInitialized = false;
Future<WebViewEnvironment?>? _webViewEnvironmentFuture;

bool get isWebViewEnvironmentInitialized => _webViewEnvironmentInitialized;

Future<WebViewEnvironment?> ensureWebViewEnvironment() {
  if (!Platform.isWindows) {
    return Future.value(null);
  }
  if (_webViewEnvironmentInitialized) {
    return Future.value(webViewEnvironment);
  }
  return _webViewEnvironmentFuture ??= () async {
    try {
      if (await WebViewEnvironment.getAvailableVersion() != null) {
        webViewEnvironment = await WebViewEnvironment.create(
          settings: WebViewEnvironmentSettings(
            userDataFolder: path.join(
              appSupportDirPath,
              'flutter_inappwebview',
            ),
          ),
        );
      }
      _webViewEnvironmentInitialized = true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('WebViewEnvironment init error: $e');
      }
    } finally {
      _webViewEnvironmentFuture = null;
    }
    return webViewEnvironment;
  }();
}

bool _mediaKitInitialized = false;
Map<String, Object>? _catcherCustomParameters;

void ensureMediaKitInitialized() {
  if (_mediaKitInitialized) return;
  MediaKit.ensureInitialized();
  _mediaKitInitialized = true;
  final params = _catcherCustomParameters;
  if (params != null) {
    try {
      final apiVersion = NativePlayer.apiVersion;
      params['MPV Api Version'] =
          '${apiVersion >> 16}.${apiVersion & 0xFFFF}';
    } catch (_) {}
  }
}

EdgeInsets? tmpPadding;
Orientation? _tmpPaddingOrientation;
int _tmpPaddingLockCount = 0;
Timer? _tmpPaddingReleaseTimer;
final ValueNotifier<int> _tmpPaddingVersion = ValueNotifier<int>(0);

/// Holds [tmpPadding] across all `MyApp._builder` rebuilds while a translucent
/// overlay (such as `GalleryViewer`) hides system bars, preventing the visible
/// underlying route from shifting when system bar insets collapse to zero.
void lockTmpPadding(EdgeInsets viewPadding, Orientation orientation) {
  _tmpPaddingReleaseTimer?.cancel();
  _tmpPaddingReleaseTimer = null;
  _tmpPaddingLockCount++;
  tmpPadding = viewPadding;
  _tmpPaddingOrientation = orientation;
}

/// Releases the [tmpPadding] hold after `showSystemBar()` is invoked, keeping
/// it briefly until native insets return (or a short safety timeout expires)
/// so closing the overlay does not flash-shift the background either.
void unlockTmpPadding() {
  if (_tmpPaddingLockCount > 0) {
    _tmpPaddingLockCount--;
  }
  if (_tmpPaddingLockCount == 0) {
    _tmpPaddingReleaseTimer?.cancel();
    _tmpPaddingReleaseTimer = Timer(const Duration(milliseconds: 240), () {
      _tmpPaddingReleaseTimer = null;
      if (_tmpPaddingLockCount == 0) {
        tmpPadding = null;
        _tmpPaddingOrientation = null;
        _tmpPaddingVersion.value++;
      }
    });
  }
}

final ValueNotifier<EdgeInsets> _ohosCutoutPx = ValueNotifier<EdgeInsets>(
  EdgeInsets.zero,
);
final Listenable _ohosPaddingListenable = Listenable.merge([
  _ohosCutoutPx,
  _tmpPaddingVersion,
]);

EdgeInsets _parseOhosCutoutPx(Object? raw) {
  if (raw is! Map) return EdgeInsets.zero;
  double read(String key) {
    final v = raw[key];
    return v is num && v.isFinite && v > 0 ? v.toDouble() : 0.0;
  }

  return EdgeInsets.fromLTRB(
    read('left'),
    read('top'),
    read('right'),
    read('bottom'),
  );
}

void _initOhosCutoutInsets() {
  if (!PlatformUtils.isOhos) return;
  const deviceChannel = MethodChannel('com.piliplus.harmony/device');
  const cutoutEvents = EventChannel('com.piliplus.harmony/cutout');
  deviceChannel
      .invokeMethod<Object?>('getCutoutInsets')
      .then((value) {
        final next = _parseOhosCutoutPx(value);
        if (_ohosCutoutPx.value != next) {
          _ohosCutoutPx.value = next;
        }
      })
      .catchError((_) {});
  cutoutEvents.receiveBroadcastStream().listen(
    (event) {
      final next = _parseOhosCutoutPx(event);
      if (_ohosCutoutPx.value != next) {
        _ohosCutoutPx.value = next;
      }
    },
    onError: (_) {},
  );
}

Future<void> _initTmpPath() async {
  tmpDirPath = (await getTemporaryDirectory()).path;
}

Future<void> _initAppPath() async {
  appSupportDirPath = (await getApplicationSupportDirectory()).path;
}

void main() async {
  ScaledWidgetsFlutterBinding.ensureInitialized();
  if (PlatformUtils.isMobile) {
    GestureBinding.instance.resamplingEnabled = true;
  }
  if (PlatformUtils.isOhos) {
    // Image decode DPR is capped at 2.25x on OHOS; cap browse imageCache at
    // 48MB (tightened further to 28MB during active video playback).
    PaintingBinding.instance.imageCache
      ..maximumSize = 150
      ..maximumSizeBytes = 48 << 20;
  } else if (Platform.isAndroid) {
    // Cap browse imageCache at 64MB on Android (tightened to 36MB during
    // active video playback).
    PaintingBinding.instance.imageCache
      ..maximumSize = 250
      ..maximumSizeBytes = 64 << 20;
  }
  await Future.wait([
    _initAppPath(),
    _initTmpPath(),
  ]);
  try {
    await GStorage.init();
  } catch (e) {
    await Utils.copyText(e.toString(), needToast: false);
    if (kDebugMode) debugPrint('GStorage init error: $e');
    DeviceUtils.exitApp();
  }
  ScaledWidgetsFlutterBinding.instance.scaleFactor = Pref.uiScale;
  Get
    ..lazyPut(AccountService.new)
    ..lazyPut(DownloadService.new);
  HttpOverrides.global = _CustomHttpOverrides();

  if (PlatformUtils.isMobile && Platform.isAndroid) {
    MaxScreenSize.init();
  }
  await Future.wait([
    () async {
      try {
        await CacheManager.ensureInitialized();
      } catch (e) {
        if (kDebugMode) {
          debugPrint('CacheManager init error: $e');
        }
      }
    }(),
    ?FontUtils.init(),
    if (Pref.dynamicColor) MyApp.initPlatformState(),
  ]);

  Request();
  Request.setCookie(deferWebCookie: true);

  SmartDialog.config.toast = SmartConfigToast(displayType: .onlyRefresh);

  FocusManager.instance.addEarlyKeyEventHandler(_onKeyEvent);

  if (PlatformUtils.isMobile) {
    if (GlobalData().horizontalScreen) {
      fullMode();
    } else {
      portraitUpMode();
    }
    _initOhosCutoutInsets();
    SystemChrome.setEnabledSystemUIMode(.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        statusBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
    );
    if (Platform.isIOS) {
      ScreenBrightnessPlatform.instance.setAutoReset(false);
    }
  }

  if (Pref.enableLog) {
    // 异常捕获 logo记录
    _catcherCustomParameters = <String, Object>{
      'Build Time': DateFormatUtils.format(
        BuildConfig.buildTime,
        format: DateFormatUtils.longFormatDs,
      ),
      'Commit Hash': BuildConfig.commitHash,
    };

    Catcher2(
      [JsonFileHandler.lazy(), const ConsoleHandler()],
      const MyApp(),
      logger: logger,
      customParameters: _catcherCustomParameters!,
    );
  } else {
    runApp(const MyApp());
  }

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (Platform.isAndroid) {
      unawaited(DisplayModeHelper.applySavedMode());
    }
    unawaited(GStorage.ensureDeferredBoxes());
    unawaited(PathUtils.ensureDownloadPath());
    if (Platform.isIOS) {
      IOSPipHelper.init();
    }
    GStorage.refreshAccountTokens();
    Request.syncPostFrameAuth();
    RequestUtils.syncHistoryStatus();
  });

  if (PlatformUtils.isDesktop) {
    final window = WindowManager.instance.getCurrent();
    if (window != null) {
      final showTitleBar = Pref.showWindowTitleBar;
      // macOS 隐藏标题栏时改用 contentUnderTitleBar，保持窗口可拖动
      final useContentUnderTitleBar = Platform.isMacOS && !showTitleBar;
      window
        ..titleBarStyle = useContentUnderTitleBar || showTitleBar
            ? .normal
            : .hidden
        ..isWindowControlButtonsVisible = true
        ..bounds = calcWindowBounds()
        ..minimumSize = kDebugMode
            ? const .new(width: 0, height: 0)
            : DeviceUtils.desktopMinSize
        ..isVisibleInTaskbar = true
        ..title = Constants.appName;
      if (useContentUnderTitleBar) window.setContentUnderTitleBar(true);
      if (Pref.isWindowMaximized) window.maximize();
      void show([_]) => window
        ..show()
        ..focus();
      switch (WidgetsBinding.instance.schedulerPhase) {
        case .idle || .postFrameCallbacks:
          WidgetsBinding.instance.scheduleFrameCallback(show);
        case .transientCallbacks || .midFrameMicrotasks || .persistentCallbacks:
          WidgetsBinding.instance.addPostFrameCallback(show);
      }
    }
  }
}

KeyEventResult _onKeyEvent(KeyEvent event) {
  if (event is KeyDownEvent && event.logicalKey == .escape) {
    _onBack();
    return .handled;
  }
  return .ignored;
}

void _onBack() {
  if (SmartDialog.checkExist()) {
    SmartDialog.dismiss();
    return;
  }

  final route = Get.routing.route;
  if (route is GetPageRoute) {
    if (route.popDisposition == .doNotPop) {
      route.onPopInvokedWithResult(false, null);
      return;
    }
  }

  if (Get.key.currentState case final navigator? when navigator.canPop()) {
    navigator.pop();
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static ColorScheme? _light, _dark;
  static ColorScheme Function(Brightness)? _dynamicSchemeBuilder;
  static Brightness? _deferredBrightness;
  static bool _deferredScheduled = false;

  static ColorScheme? _resolveDynamicColorScheme(Brightness brightness) {
    if (!Pref.dynamicColor) return null;
    if (brightness == Brightness.dark) {
      return _dark ??= _dynamicSchemeBuilder?.call(Brightness.dark);
    }
    return _light ??= _dynamicSchemeBuilder?.call(Brightness.light);
  }

  static ThemeData _buildThemeForBrightness(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final dynamicScheme = _resolveDynamicColorScheme(brightness);

    final ColorScheme colorScheme;
    final bool isDynamic;
    if (dynamicScheme != null) {
      colorScheme = dynamicScheme;
      isDynamic = true;
    } else {
      isDynamic = false;
      final customColor = Pref.customColor;
      final brandColor =
          colorThemeTypes.elementAtOrNull(customColor)?.color ??
          Color(customColor);
      colorScheme = brandColor.asColorSchemeSeed(
        Pref.schemeVariant,
        brightness,
      );
    }

    final theme = ThemeUtils.getThemeData(
      isDark: isDark,
      colorScheme: colorScheme,
      isDynamic: isDynamic,
    );
    if (isDark) {
      ThemeUtils.darkTheme = theme;
    } else {
      ThemeUtils.lightTheme = theme;
    }
    return theme;
  }

  static (ThemeData, ThemeData) getAllTheme() {
    _deferredBrightness = null;
    return (
      _buildThemeForBrightness(Brightness.light),
      _buildThemeForBrightness(Brightness.dark),
    );
  }

  static void _scheduleDeferredTheme() {
    if (_deferredScheduled || _deferredBrightness == null) return;
    _deferredScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _deferredScheduled = false;
      ensureDeferredTheme();
    });
  }

  static void ensureDeferredTheme() {
    final deferred = _deferredBrightness;
    if (deferred == null) return;
    _deferredBrightness = null;
    final theme = _buildThemeForBrightness(deferred);
    final rootController = Get.rootController;
    if (deferred == Brightness.dark) {
      rootController.darkTheme = theme;
      if (ThemeUtils.themeMode != ThemeMode.light) {
        rootController.update();
      }
    } else {
      rootController.theme = theme;
      if (ThemeUtils.themeMode != ThemeMode.dark) {
        rootController.update();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ThemeUtils.themeMode = Pref.themeMode;
    final ThemeData light, dark;
    switch (themeMode) {
      case ThemeMode.light:
        _deferredBrightness = Brightness.dark;
        light = _buildThemeForBrightness(Brightness.light);
        ThemeUtils.darkTheme = dark = light;
        _scheduleDeferredTheme();
      case ThemeMode.dark:
        _deferredBrightness = Brightness.light;
        dark = _buildThemeForBrightness(Brightness.dark);
        ThemeUtils.lightTheme = light = dark;
        _scheduleDeferredTheme();
      case ThemeMode.system:
        (light, dark) = getAllTheme();
    }
    return GetMaterialApp(
      title: Constants.appName,
      theme: light,
      darkTheme: dark,
      themeMode: themeMode,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      locale: const Locale("zh", "CN"),
      fallbackLocale: const Locale("zh", "CN"),
      supportedLocales: const [Locale("zh", "CN"), Locale("en", "US")],
      initialRoute: '/',
      getPages: Routes.getPages,
      defaultTransition:
          PlatformUtils.isOhos && Pref.pageTransition == Transition.native
          ? Transition.cupertino
          : Pref.pageTransition,
      builder: FlutterSmartDialog.init(
        toastBuilder: CustomToast.new,
        loadingBuilder: LoadingWidget.new,
        notifyStyle: const FlutterSmartNotifyStyle(
          warningBuilder: NotifyWarning.new,
        ),
        builder: _builder,
      ),
      navigatorObservers: [
        routeObserver,
        FlutterSmartDialog.observer,
      ],
      scrollBehavior: PlatformUtils.isDesktop || PlatformUtils.isOhos
          ? const CustomScrollBehavior()
          : null,
    );
  }

  static Widget _builder(BuildContext context, Widget? child) {
    final uiScale = Pref.uiScale;
    final mediaQuery = MediaQuery.of(context);
    final textScaler = TextScaler.linear(Pref.defaultTextScale);

    Widget buildWithCutout(EdgeInsets cutoutPx) {
      EdgeInsets? savedTmpPadding = tmpPadding;
      if (savedTmpPadding != null) {
        if (_tmpPaddingOrientation != null &&
            mediaQuery.orientation != _tmpPaddingOrientation) {
          _tmpPaddingReleaseTimer?.cancel();
          _tmpPaddingReleaseTimer = null;
          tmpPadding = null;
          _tmpPaddingOrientation = null;
          savedTmpPadding = null;
        } else if (_tmpPaddingLockCount == 0) {
          final hasInsets = mediaQuery.padding != EdgeInsets.zero;
          if (_tmpPaddingReleaseTimer == null || hasInsets) {
            _tmpPaddingReleaseTimer?.cancel();
            _tmpPaddingReleaseTimer = null;
            tmpPadding = null;
            _tmpPaddingOrientation = null;
            if (hasInsets) {
              savedTmpPadding = null;
            }
          }
        }
      }
      final effectiveDpr = mediaQuery.devicePixelRatio * uiScale;
      final cutoutDp = effectiveDpr > 0 && cutoutPx != EdgeInsets.zero
          ? cutoutPx / effectiveDpr
          : EdgeInsets.zero;
      final scaledViewInsetsBottom = uiScale != 1.0
          ? mediaQuery.viewInsets.bottom / uiScale
          : mediaQuery.viewInsets.bottom;
      final basePadding = savedTmpPadding != null
          ? EdgeInsets.only(
              left: savedTmpPadding.left,
              top: savedTmpPadding.top,
              right: savedTmpPadding.right,
              bottom: math.max(
                0.0,
                savedTmpPadding.bottom - scaledViewInsetsBottom,
              ),
            )
          : (uiScale != 1.0 ? mediaQuery.padding / uiScale : mediaQuery.padding);
      final baseViewPadding = savedTmpPadding ??
          (uiScale != 1.0
              ? mediaQuery.viewPadding / uiScale
              : mediaQuery.viewPadding);
      final mergedPadding = cutoutDp == EdgeInsets.zero
          ? (uiScale != 1.0 ? basePadding : (savedTmpPadding != null ? basePadding : null))
          : EdgeInsets.only(
              left: math.max(basePadding.left, cutoutDp.left),
              top: math.max(basePadding.top, cutoutDp.top),
              right: math.max(basePadding.right, cutoutDp.right),
              bottom: math.max(
                basePadding.bottom,
                math.max(0.0, cutoutDp.bottom - scaledViewInsetsBottom),
              ),
            );
      final mergedViewPadding = cutoutDp == EdgeInsets.zero
          ? (uiScale != 1.0 ? baseViewPadding : savedTmpPadding)
          : EdgeInsets.only(
              left: math.max(baseViewPadding.left, cutoutDp.left),
              top: math.max(baseViewPadding.top, cutoutDp.top),
              right: math.max(baseViewPadding.right, cutoutDp.right),
              bottom: math.max(baseViewPadding.bottom, cutoutDp.bottom),
            );

      Widget content = MediaQuery(
        data: uiScale != 1.0
            ? mediaQuery.copyWith(
                textScaler: textScaler,
                size: mediaQuery.size / uiScale,
                padding: mergedPadding,
                viewInsets: mediaQuery.viewInsets / uiScale,
                viewPadding: mergedViewPadding,
                devicePixelRatio: effectiveDpr,
              )
            : mediaQuery.copyWith(
                textScaler: textScaler,
                padding: mergedPadding,
                viewPadding: mergedViewPadding,
              ),
        child: child!,
      );
      if (PlatformUtils.isDesktop) {
        content = BackDetector(
          onBack: _onBack,
          child: content,
        );
      }
      return content;
    }

    if (PlatformUtils.isOhos) {
      return ListenableBuilder(
        listenable: _ohosPaddingListenable,
        builder: (_, _) => buildWithCutout(_ohosCutoutPx.value),
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: _tmpPaddingVersion,
      builder: (_, _, _) => buildWithCutout(EdgeInsets.zero),
    );
  }

  /// from [DynamicColorBuilderState.initPlatformState]
  static Future<bool> initPlatformState() async {
    if (_dynamicSchemeBuilder != null || _light != null || _dark != null) {
      return true;
    }
    // Platform messages may fail, so we use a try/catch PlatformException.
    try {
      final colors = await DynamicColorPlugin.channel.invokeMethod(
        DynamicColorPlugin.methodName,
      );

      if (colors != null) {
        final corePalettes = CorePalettesExt.fromList(colors.toList());
        if (kDebugMode) {
          debugPrint('dynamic_color: Core palette detected.');
        }
        _dynamicSchemeBuilder = (brightness) =>
            corePalettes.toColorScheme(brightness: brightness);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain core palette.');
      }
    } on MissingPluginException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Core palette plugin unavailable.');
      }
    }

    try {
      final Color? accentColor = await DynamicColorPlugin.getAccentColor();

      if (accentColor != null) {
        if (kDebugMode) {
          debugPrint('dynamic_color: Accent color detected.');
        }
        final variant = Pref.schemeVariant;
        _dynamicSchemeBuilder = (brightness) =>
            accentColor.asColorSchemeSeed(variant, brightness);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain accent color.');
      }
    } on MissingPluginException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Accent color plugin unavailable.');
      }
    }
    if (kDebugMode) {
      debugPrint('dynamic_color: Dynamic color not detected on this device.');
    }
    GStorage.setting.put(SettingBoxKey.dynamicColor, false);
    return false;
  }
}

class _CustomHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    // ..maxConnectionsPerHost = 32
    /// The default value is 15 seconds.
    //   ..idleTimeout = const Duration(seconds: 15);
    if (kDebugMode || Pref.badCertificateCallback) {
      client.badCertificateCallback = (cert, host, port) => true;
    }
    return client;
  }
}
