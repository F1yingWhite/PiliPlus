import 'dart:math' show pow;

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/widgets.dart' show BuildContext, MediaQuery;

const unitArr = ['B', 'K', 'M', 'G', 'T', 'P'];

extension ImageExtension on num {
  int? cacheSize(BuildContext context) {
    if (!isFinite || this <= 0) {
      return null;
    }
    final rawDpr = MediaQuery.devicePixelRatioOf(context);
    if (!rawDpr.isFinite || rawDpr <= 0) {
      return null;
    }
    final dpr = PlatformUtils.isOhos && rawDpr > 2.25 ? 2.25 : rawDpr;
    final scaled = this * dpr;
    if (!scaled.isFinite) {
      return null;
    }
    final res = scaled.round();
    return res > 0 ? res : null;
  }

  String get formatSize {
    if (!isFinite || this <= 0) {
      return '0.00B';
    }
    var value = this;
    int index = 0;
    while (value >= 1024) {
      index++;
      value = value / 1024;
      if (index == unitArr.length - 1) break;
    }
    return '${value.toStringAsFixed(2)}${unitArr[index]}';
  }
}

extension IntExt on int? {
  int? operator +(int other) => this == null ? null : this! + other;
  int? operator -(int other) => this == null ? null : this! - other;
}

extension DoubleExt on double {
  double toPrecision(int fractionDigits) {
    final mod = pow(10, fractionDigits).toDouble();
    return (this * mod).roundToDouble() / mod;
  }

  bool equals(double other, [double epsilon = 1e-10]) =>
      (this - other).abs() < epsilon;

  double lerp(double a, double b) {
    assert(
      a.isFinite,
      'Cannot interpolate between finite and non-finite values',
    );
    assert(
      b.isFinite,
      'Cannot interpolate between finite and non-finite values',
    );
    assert(isFinite, 't must be finite when interpolating between values');
    return a * (1.0 - this) + b * this;
  }
}
