import 'dart:async';
import 'dart:io' show Platform;

import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart'
    show SystemChrome, SystemUiOverlay, DeviceOrientation;

bool _isDesktopFullScreen = false;

void enterDesktopFullScreen({bool inAppFullScreen = false}) {
  if (!inAppFullScreen && !_isDesktopFullScreen) {
    WindowController.instance.window?.isFullScreen = _isDesktopFullScreen =
        true;
  }
}

void exitDesktopFullScreen() {
  if (_isDesktopFullScreen) {
    WindowController.instance.window?.isFullScreen = _isDesktopFullScreen =
        false;
  }
}

List<DeviceOrientation>? _lastOrientation;
Future<void>? _setPreferredOrientations(
  List<DeviceOrientation> orientations, {
  bool force = false,
}) {
  if (DeviceUtils.isChromeOS) return null;

  if (!force && !PlatformUtils.isOhos && _lastOrientation == orientations) {
    return null;
  }
  _lastOrientation = orientations;
  return SystemChrome.setPreferredOrientations(orientations);
}

Future<void>? portraitUpMode({bool force = false}) {
  return _setPreferredOrientations(const [.portraitUp], force: force);
}

Future<void>? portraitDownMode({bool force = false}) {
  return _setPreferredOrientations(const [.portraitDown], force: force);
}

Future<void>? landscapeLeftMode({bool force = false}) {
  return _setPreferredOrientations(const [.landscapeLeft], force: force);
}

Future<void>? landscapeRightMode({bool force = false}) {
  return _setPreferredOrientations(const [.landscapeRight], force: force);
}

Future<void>? fullMode({bool force = false}) {
  return _setPreferredOrientations(
    const [.portraitUp, .portraitDown, .landscapeLeft, .landscapeRight],
    force: force,
  );
}

bool _showSystemBar = true;
bool get showSystemBar_ => _showSystemBar;
Future<void>? hideSystemBar({bool force = false}) {
  if (!force && !PlatformUtils.isOhos && !_showSystemBar) {
    return null;
  }
  _showSystemBar = false;
  return SystemChrome.setEnabledSystemUIMode(.immersiveSticky);
}

//退出全屏显示
Future<void>? showSystemBar({bool force = false}) {
  if (!force && !PlatformUtils.isOhos && _showSystemBar) {
    return null;
  }
  _showSystemBar = true;
  return SystemChrome.setEnabledSystemUIMode(
    Platform.isAndroid && DeviceUtils.sdkInt < 29 ? .manual : .edgeToEdge,
    overlays: SystemUiOverlay.values,
  );
}
