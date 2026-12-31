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
  static const double _minOpacity = 0.45;
  static const double _maxOpacity = 1.0;

  Ticker? _ticker;
  double _value = _maxOpacity;

  @override
  double get value => _value;

  @override
  AnimationStatus get status => AnimationStatus.forward;

  void _onTick(Duration elapsed) {
    final phase = (elapsed.inMicroseconds % _periodMicros) / _periodMicros;
    final t = 0.5 * (1.0 + math.cos(phase * 2.0 * math.pi));
    _value = _minOpacity + (_maxOpacity - _minOpacity) * t;
    notifyListeners();
  }

  @override
  void didStartListening() {
    _ticker ??= Ticker(_onTick, debugLabel: 'SharedSkeletonPulse');
    if (!_ticker!.isActive) {
      _ticker!.start();
    }
  }

  @override
  void didStopListening() {
    _ticker?.stop();
    _ticker?.dispose();
    _ticker = null;
    _value = _maxOpacity;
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
