import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

class _SharedSkeletonPulse extends Animation<double>
    with
        AnimationLazyListenerMixin,
        AnimationLocalListenersMixin,
        AnimationLocalStatusListenersMixin {
  _SharedSkeletonPulse._();

  static final _SharedSkeletonPulse instance = _SharedSkeletonPulse._();

  static const int _periodMicros = 1400000;
  static const Duration _minStep = Duration(milliseconds: 33);
  static const double _minOpacity = 0.45;
  static const double _maxOpacity = 1.0;

  Ticker? _ticker;
  double _value = _maxOpacity;
  int _lastAlpha = 255;
  Duration? _lastNotifiedElapsed;

  @override
  double get value => _value;

  @override
  AnimationStatus get status => AnimationStatus.forward;

  void _onTick(Duration elapsed) {
    final lastElapsed = _lastNotifiedElapsed;
    if (lastElapsed != null && elapsed - lastElapsed < _minStep) {
      return;
    }
    final phase = (elapsed.inMicroseconds % _periodMicros) / _periodMicros;
    final t = 0.5 * (1.0 + math.cos(phase * 2.0 * math.pi));
    final nextValue = _minOpacity + (_maxOpacity - _minOpacity) * t;
    final nextAlpha = (nextValue * 255).round();
    if (nextAlpha == _lastAlpha) {
      return;
    }
    _lastNotifiedElapsed = elapsed;
    _lastAlpha = nextAlpha;
    _value = nextValue;
    notifyListeners();
  }

  @override
  void didStartListening() {
    _ticker ??= Ticker(_onTick, debugLabel: 'SharedSkeletonPulse');
    if (!_ticker!.isActive) {
      _lastNotifiedElapsed = null;
      _lastAlpha = (_value * 255).round();
      _ticker!.start();
    }
  }

  @override
  void didStopListening() {
    _ticker?.stop();
    _ticker?.dispose();
    _ticker = null;
    _value = _maxOpacity;
    _lastAlpha = 255;
    _lastNotifiedElapsed = null;
  }
}

class Skeleton extends StatelessWidget {
  final Widget child;

  const Skeleton({super.key, required this.child});

  static Color blockColor(ColorScheme colorScheme) =>
      colorScheme.surface == Colors.black
      ? colorScheme.surfaceContainerHigh
      : colorScheme.onInverseSurface;

  @override
  Widget build(BuildContext context) {
    final enabled = TickerMode.valuesOf(context).enabled;
    return RepaintBoundary(
      child: FadeTransition(
        opacity: enabled
            ? _SharedSkeletonPulse.instance
            : kAlwaysCompleteAnimation,
        child: child,
      ),
    );
  }
}
