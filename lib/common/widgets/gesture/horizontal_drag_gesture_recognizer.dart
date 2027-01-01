import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show PlatformDispatcher;
import 'package:flutter/gestures.dart'
    show
        Offset,
        GestureRecognizer,
        PointerDownEvent,
        HorizontalDragGestureRecognizer,
        DeviceGestureSettings,
        PointerDeviceKind,
        kPrecisePointerHitSlop,
        kTouchSlop,
        PointerPanZoomStartEvent;

mixin InitialPositionMixin on GestureRecognizer {
  Offset? _initialPosition;
  Offset? get initialPosition => _initialPosition;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _initialPosition = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    _initialPosition = event.position;
    super.addAllowedPointerPanZoom(event);
  }
}

class CustomHorizontalDragGestureRecognizer
    extends HorizontalDragGestureRecognizer
    with InitialPositionMixin {
  CustomHorizontalDragGestureRecognizer({
    super.debugOwner,
    super.supportedDevices,
    super.allowedButtonsFilter,
  });

  @override
  DeviceGestureSettings get gestureSettings {
    if (_touchSlopHSettings.touchSlop != touchSlopH) {
      _touchSlopHSettings = DeviceGestureSettings(touchSlop: touchSlopH);
    }
    return _touchSlopHSettings;
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    return _computeHitSlop(
      globalDistanceMoved.abs(),
      gestureSettings,
      pointerDeviceKind,
      _initialPosition,
      lastPosition.global,
    );
  }

  @override
  Type get runtimeType => HorizontalDragGestureRecognizer;
}

double touchSlopH = Pref.touchSlopH;
DeviceGestureSettings _touchSlopHSettings = DeviceGestureSettings(
  touchSlop: touchSlopH,
);

bool _computeHitSlop(
  double globalDistanceMoved,
  DeviceGestureSettings settings,
  PointerDeviceKind kind,
  Offset? initialPosition,
  Offset lastPosition,
) {
  switch (kind) {
    case .mouse:
      return globalDistanceMoved > kPrecisePointerHitSlop;
    case .stylus:
    case .invertedStylus:
    case .unknown:
    case .touch:
    case .trackpad:
      return initialPosition != null &&
          globalDistanceMoved > (settings.touchSlop ?? kTouchSlop) &&
          _calcAngle(initialPosition, lastPosition);
  }
}

bool _calcAngle(Offset initialPosition, Offset lastPosition) {
  final offset = lastPosition - initialPosition;
  return offset.dx.abs() > offset.dy.abs() * 3;
}

final deviceTouchSlop = _calcDeviceTouchSlop();

double _calcDeviceTouchSlop() {
  final view = PlatformDispatcher.instance.views.firstOrNull;
  if (view == null) return kTouchSlop;
  final physicalTouchSlop = view.gestureSettings.physicalTouchSlop;
  if (physicalTouchSlop == null) return kTouchSlop;
  final dpr = view.devicePixelRatio > 0 && view.devicePixelRatio.isFinite
      ? view.devicePixelRatio
      : 1.0;
  return physicalTouchSlop / dpr;
}
