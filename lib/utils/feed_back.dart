import 'dart:async' show unawaited;

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show HapticFeedback, MethodChannel;

const MethodChannel _kHarmonyDeviceChannel = MethodChannel(
  'com.piliplus.harmony/device',
);

bool enableFeedback = Pref.feedBackEnable;

void _triggerOhosHaptic(
  int durationMs,
  Future<void> Function() fallback,
) {
  try {
    unawaited(
      _kHarmonyDeviceChannel
          .invokeMethod<void>(
            'haptic',
            <String, int>{'durationMs': durationMs},
          )
          .catchError((Object _) {
            try {
              return fallback().catchError((Object _) {});
            } catch (_) {}
          }),
    );
  } catch (_) {
    try {
      unawaited(fallback().catchError((Object _) {}));
    } catch (_) {}
  }
}

void feedBack() {
  if (!enableFeedback) return;
  if (PlatformUtils.isOhos) {
    _triggerOhosHaptic(10, HapticFeedback.lightImpact);
  } else {
    HapticFeedback.lightImpact();
  }
}

void feedBackSelection() {
  if (!enableFeedback) return;
  if (PlatformUtils.isOhos) {
    _triggerOhosHaptic(10, HapticFeedback.selectionClick);
  } else {
    HapticFeedback.selectionClick();
  }
}

void feedBackLight() {
  if (!enableFeedback) return;
  if (PlatformUtils.isOhos) {
    _triggerOhosHaptic(12, HapticFeedback.lightImpact);
  } else {
    HapticFeedback.lightImpact();
  }
}

void feedBackMedium() {
  if (!enableFeedback) return;
  if (PlatformUtils.isOhos) {
    _triggerOhosHaptic(20, HapticFeedback.mediumImpact);
  } else {
    HapticFeedback.mediumImpact();
  }
}
