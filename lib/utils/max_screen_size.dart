import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:PiliPlus/pages/setting/pages/display_mode.dart'
    show DisplayModeHelper;
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

abstract final class MaxScreenSize {
  static int? _maxWidth;
  static int? _maxHeight;

  static void init() {
    if (!Platform.isAndroid) return;
    _initScreenSize();
    final func = Runnable.implement($Runnable(run: _onConfigurationChanged));
    AndroidHelper$ToDart.onConfigurationChanged = func;
    func.release();
    PiliAndroidHelper.initPipModeListener();
  }

  static void _onConfigurationChanged() {
    _initScreenSize();
    unawaited(DisplayModeHelper.applySavedMode());
  }

  static void _initScreenSize() {
    final size = PiliAndroidHelper.maxScreenSize();
    if (size != null) {
      _maxWidth = size.$1;
      _maxHeight = size.$2;
    }
  }

  static bool isWindowMode({required num width, required num height}) {
    if (Platform.isAndroid) {
      if (_maxWidth == null || _maxHeight == null) return false;
      final w = width.round();
      final h = height.round();
      final matchesNormal =
          (w - _maxWidth!).abs() <= 2 && (h - _maxHeight!).abs() <= 2;
      final matchesRotated =
          (w - _maxHeight!).abs() <= 2 && (h - _maxWidth!).abs() <= 2;
      return !(matchesNormal || matchesRotated);
    }
    if (PlatformUtils.isOhos) {
      try {
        final view =
            WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
        if (view == null) return false;
        final display = view.display;
        final dpr = display.devicePixelRatio;
        if (dpr <= 0 || display.size.isEmpty) return false;
        final displayWidth = display.size.width / dpr;
        final displayHeight = display.size.height / dpr;
        if (displayWidth <= 0 || displayHeight <= 0) return false;
        final w = width.toDouble();
        final h = height.toDouble();
        final matchesNormal =
            w >= displayWidth * 0.9 && h >= displayHeight * 0.9;
        final matchesRotated =
            w >= displayHeight * 0.9 && h >= displayWidth * 0.9;
        return !(matchesNormal || matchesRotated);
      } catch (_) {
        return false;
      }
    }
    return false;
  }
}
