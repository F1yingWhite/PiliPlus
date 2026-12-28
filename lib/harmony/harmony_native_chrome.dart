import 'dart:async' show scheduleMicrotask, unawaited;
import 'dart:convert' show jsonEncode;

import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, VoidCallback;
import 'package:flutter/services.dart'
    show MethodCall, MethodChannel, MissingPluginException, PlatformException;
import 'package:material_ui/material_ui.dart' show Color, ValueChanged;

/// Dock item payload synced to native ArkUI `NativeFloatingDock`.
class HarmonyNativeDockItem {
  const HarmonyNativeDockItem({
    required this.key,
    required this.label,
    this.badgeCount = 0,
  });

  final String key;
  final String label;
  final int badgeCount;

  Map<String, Object> toJson() => <String, Object>{
    'key': key,
    'label': label,
    'badgeCount': badgeCount,
  };
}

/// Bridge between Flutter (`HarmonyMainShell` / `HarmonyHomePage`) and the
/// native HarmonyOS 7 HDS ArkUI chrome overlay layered directly over
/// `FlutterPage` in `ohos/entry/src/main/ets/pages/Index.ets`
/// (`MethodChannel('com.piliplus.harmony/chrome')`).
///
/// Zero HCPP, zero `PlatformView`: `FlutterPage` stays a 100% pure untouched
/// `XComponent`, while HarmonyOS `RenderService` renders real `HdsTabs`
/// `MaterialNGFilter[FrostedGlass]` capsules + single-pass GPU
/// `linearGradientBlur` directly over it.
class HarmonyNativeChrome {
  HarmonyNativeChrome._();

  static final HarmonyNativeChrome instance = HarmonyNativeChrome._();

  static const MethodChannel _channel = MethodChannel(
    'com.piliplus.harmony/chrome',
  );

  /// Reactive readiness flag: `true` only on native HarmonyOS API 26+ after
  /// `BiliChromePlugin.isSupported()` succeeds.
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  bool _initialized = false;
  bool _flushScheduled = false;

  // Callbacks invoked when the user taps native ArkUI chrome controls.
  VoidCallback? _onSearchTap;
  VoidCallback? _onHomeSearchTap;
  VoidCallback? _onAvatarTap;
  VoidCallback? _onMessageTap;
  ValueChanged<int>? _onSubTabTap;
  ValueChanged<int>? _onDockTap;

  // Shell-owned state
  bool _shellMounted = false;
  bool _routeCurrent = true;
  int _activeShellTab = 0;
  String _activeNavKey = 'home';
  bool _showDock = false;
  double _dockHideFraction = 0.0;
  double _sinkProgress = 0.0;
  bool _isDark = false;
  String _accentColor = '#FB7299';
  bool _glassEnabled = true;
  bool _reduceMotion = false;
  bool _isLeftHanded = false;
  String _avatarUrl = '';
  bool _isLogin = false;
  bool _isAnonymous = false;
  int _unreadCount = 0;
  String _dockItemsJson = '[]';
  double _statusBarInset = 0.0;
  double _bottomInset = 0.0;

  // Home-owned state
  bool _homeShowHeader = true;
  bool _homeHasSubTabs = true;
  double _headerFade = 0.0;
  String _searchHint = '搜视频、番剧或 UP 主';
  String _homeTabsJson = '["直播","推荐","热门","分区","番剧","影视"]';
  int _homeTabIndex = 1;
  double _homeTabPosition = 1.0;

  // Last transmitted values for minimal diff updates over MethodChannel.
  final Map<String, Object> _lastSent = <String, Object>{};

  /// Initializes the MethodChannel handler and probes native HDS support.
  Future<void> init() async {
    if (_initialized || !HarmonyPlatform.isNativeOhos) {
      return;
    }
    _initialized = true;
    _channel.setMethodCallHandler(_handleNativeCall);
    try {
      final supported = await _channel.invokeMethod<bool>('isSupported');
      if (supported == true) {
        enabled.value = true;
        _lastSent.clear();
        _flushNow();
      }
    } on MissingPluginException {
      enabled.value = false;
    } on PlatformException {
      enabled.value = false;
    }
  }

  Future<Object?> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onSearchTap':
        (_onHomeSearchTap ?? _onSearchTap)?.call();
        return null;
      case 'onAvatarTap':
        _onAvatarTap?.call();
        return null;
      case 'onMessageTap':
        _onMessageTap?.call();
        return null;
      case 'onSubTabTap':
        final args = call.arguments;
        if (args is Map && args['index'] is num) {
          _onSubTabTap?.call((args['index'] as num).toInt());
        }
        return null;
      case 'onDockTap':
        final args = call.arguments;
        if (args is Map && args['index'] is num) {
          _onDockTap?.call((args['index'] as num).toInt());
        }
        return null;
      default:
        return null;
    }
  }

  void bindShellCallbacks({
    required ValueChanged<int> onDockTap,
    required VoidCallback onAvatarTap,
    required VoidCallback onMessageTap,
    required VoidCallback onSearchTap,
  }) {
    _onDockTap = onDockTap;
    _onAvatarTap = onAvatarTap;
    _onMessageTap = onMessageTap;
    _onSearchTap = onSearchTap;
  }

  void unbindShellCallbacks({
    required ValueChanged<int> onDockTap,
    required VoidCallback onAvatarTap,
    required VoidCallback onMessageTap,
    required VoidCallback onSearchTap,
  }) {
    if (identical(_onDockTap, onDockTap)) _onDockTap = null;
    if (identical(_onAvatarTap, onAvatarTap)) _onAvatarTap = null;
    if (identical(_onMessageTap, onMessageTap)) _onMessageTap = null;
    if (identical(_onSearchTap, onSearchTap)) _onSearchTap = null;
    _shellMounted = false;
    _flushNow();
  }

  void bindHomeCallbacks({
    required VoidCallback onSearchTap,
    required ValueChanged<int> onSubTabTap,
  }) {
    _onHomeSearchTap = onSearchTap;
    _onSubTabTap = onSubTabTap;
  }

  void unbindHomeCallbacks({
    required VoidCallback onSearchTap,
    required ValueChanged<int> onSubTabTap,
  }) {
    if (identical(_onHomeSearchTap, onSearchTap)) _onHomeSearchTap = null;
    if (identical(_onSubTabTap, onSubTabTap)) _onSubTabTap = null;
  }

  /// Updates shell-level state from `HarmonyMainShell`.
  void updateShellState({
    required bool routeCurrent,
    required int activeShellTab,
    required String activeNavKey,
    required bool showDock,
    required double dockHideFraction,
    required double sinkProgress,
    required bool isDark,
    required Color accentColor,
    required bool glassEnabled,
    required bool reduceMotion,
    required bool isLeftHanded,
    required String avatarUrl,
    required bool isLogin,
    required bool isAnonymous,
    required int unreadCount,
    required List<HarmonyNativeDockItem> dockItems,
    required double statusBarInset,
    required double bottomInset,
    bool immediate = false,
  }) {
    _shellMounted = true;
    final wasVisible = _computeVisible();

    _routeCurrent = routeCurrent;
    _activeShellTab = activeShellTab;
    _activeNavKey = activeNavKey;
    _showDock = showDock;
    _dockHideFraction = dockHideFraction.clamp(0.0, 1.0);
    _sinkProgress = sinkProgress.clamp(0.0, 1.0);
    _isDark = isDark;
    _accentColor = _toHexRgb(accentColor);
    _glassEnabled = glassEnabled;
    _reduceMotion = reduceMotion;
    _isLeftHanded = isLeftHanded;
    _avatarUrl = avatarUrl;
    _isLogin = isLogin;
    _isAnonymous = isAnonymous;
    _unreadCount = unreadCount < 0 ? 0 : unreadCount;
    _dockItemsJson = jsonEncode(
      dockItems.map((HarmonyNativeDockItem e) => e.toJson()).toList(),
    );
    _statusBarInset = statusBarInset.isFinite && statusBarInset >= 0
        ? statusBarInset
        : 0.0;
    _bottomInset = bottomInset.isFinite && bottomInset >= 0 ? bottomInset : 0.0;

    final nowVisible = _computeVisible();
    if (immediate || (wasVisible && !nowVisible)) {
      _flushNow();
    } else {
      _scheduleFlush();
    }
  }

  /// Updates home-tab-specific state from `HarmonyHomePage`.
  void updateHomeState({
    bool? showHeader,
    bool? hasSubTabs,
    double? headerFade,
    String? searchHint,
    List<String>? homeTabs,
    int? homeTabIndex,
    double? homeTabPosition,
  }) {
    if (showHeader != null) _homeShowHeader = showHeader;
    if (hasSubTabs != null) _homeHasSubTabs = hasSubTabs;
    if (headerFade != null) _headerFade = headerFade.clamp(0.0, 1.0);
    if (searchHint != null) _searchHint = searchHint;
    if (homeTabs != null) _homeTabsJson = jsonEncode(homeTabs);
    if (homeTabIndex != null) _homeTabIndex = homeTabIndex;
    if (homeTabPosition != null && homeTabPosition.isFinite) {
      _homeTabPosition = homeTabPosition;
    }
    _scheduleFlush();
  }

  bool _computeVisible() {
    return _shellMounted && _routeCurrent && _sinkProgress < 0.95;
  }

  void _scheduleFlush() {
    if (!enabled.value || _flushScheduled) {
      return;
    }
    _flushScheduled = true;
    scheduleMicrotask(() {
      _flushScheduled = false;
      _flushNow();
    });
  }

  void _flushNow() {
    if (!enabled.value) {
      return;
    }
    final visible = _computeVisible();
    final isHomeTab = _activeNavKey == 'home';
    final showHomeHeader = visible && isHomeTab && _homeShowHeader;
    final showSubTabs =
        visible && isHomeTab && (_homeShowHeader || _homeHasSubTabs);
    final showTopBlur = showSubTabs && _glassEnabled;
    final effectiveShowDock = visible && _showDock;

    final fullState = <String, Object>{
      'visible': visible,
      'activeShellTab': _activeShellTab,
      'showHomeHeader': showHomeHeader,
      'showSubTabs': showSubTabs,
      'showTopBlur': showTopBlur,
      'showDock': effectiveShowDock,
      'dockHideFraction': _quantize(_dockHideFraction, 0.005),
      'headerFade': _quantize(_headerFade, 0.005),
      'sinkProgress': _quantize(_sinkProgress, 0.005),
      'isDark': _isDark,
      'accentColor': _accentColor,
      'glassEnabled': _glassEnabled,
      'reduceMotion': _reduceMotion,
      'isLeftHanded': _isLeftHanded,
      'searchHint': _searchHint,
      'avatarUrl': _avatarUrl,
      'isLogin': _isLogin,
      'isAnonymous': _isAnonymous,
      'unreadCount': _unreadCount,
      'homeTabsJson': _homeTabsJson,
      'homeTabIndex': _homeTabIndex,
      'homeTabPosition': _quantize(_homeTabPosition, 0.01),
      'dockItemsJson': _dockItemsJson,
      'statusBarInset': _quantize(_statusBarInset, 0.5),
      'bottomInset': _quantize(_bottomInset, 0.5),
    };

    final diff = <String, Object>{};
    fullState.forEach((String key, Object value) {
      if (_lastSent[key] != value) {
        _lastSent[key] = value;
        diff[key] = value;
      }
    });
    if (diff.isEmpty) {
      return;
    }
    unawaited(_sendPatch(diff));
  }

  Future<void> _sendPatch(Map<String, Object> patch) async {
    try {
      await _channel.invokeMethod<void>('updateState', patch);
    } on MissingPluginException {
      // Ignore if host plugin detached.
    } on PlatformException {
      // Ignore transient platform channel errors.
    }
  }

  static double _quantize(double value, double step) {
    if (!value.isFinite) return 0.0;
    if (value == 0.0 || value == 1.0) return value;
    return (value / step).round() * step;
  }

  static String _toHexRgb(Color color) {
    final r = (color.r * 255.0).round().clamp(0, 255);
    final g = (color.g * 255.0).round().clamp(0, 255);
    final b = (color.b * 255.0).round().clamp(0, 255);
    final hex =
        r.toRadixString(16).padLeft(2, '0') +
        g.toRadixString(16).padLeft(2, '0') +
        b.toRadixString(16).padLeft(2, '0');
    return '#${hex.toUpperCase()}';
  }
}
