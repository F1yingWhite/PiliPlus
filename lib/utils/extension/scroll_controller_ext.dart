import 'package:flutter/widgets.dart'
    show ScrollController, Curves, ScrollPosition;

extension ScrollControllerExt on ScrollController {
  void animToTop() => animTo(0);

  void animTo(
    double offset, {
    Duration duration = const Duration(milliseconds: 500),
  }) {
    if (!hasClients) return;
    if (positions.length == 1) {
      position.animTo(offset, duration: duration);
    } else {
      for (final pos in List<ScrollPosition>.of(positions)) {
        pos.animTo(offset, duration: duration);
      }
    }
  }

  void jumpToTop() {
    if (!hasClients) return;
    if (positions.length == 1) {
      position.jumpToTop();
    } else {
      for (final pos in List<ScrollPosition>.of(positions)) {
        pos.jumpToTop();
      }
    }
  }
}

extension ScrollPositionExt on ScrollPosition {
  void animToTop() => animTo(0);

  void animTo(
    double offset, {
    Duration duration = const Duration(milliseconds: 500),
  }) {
    if (!hasPixels || !hasViewportDimension) return;
    if ((offset - pixels).abs() >= viewportDimension * 7) {
      jumpTo(offset);
    } else {
      animateTo(
        offset,
        duration: duration,
        curve: Curves.easeInOut,
      );
    }
  }

  void jumpToTop() {
    if (!hasPixels) return;
    jumpTo(0);
  }
}
