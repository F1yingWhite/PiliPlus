import 'package:PiliPlus/utils/extension/context_ext.dart';
import 'package:collection/collection.dart' show IterableExtension;
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart'
    show ExtendedNestedScrollViewState;
import 'package:flutter/widgets.dart' show Curves;

extension ExtendedNestedScrollViewStateExt on ExtendedNestedScrollViewState {
  void refresh() => context.refresh();

  void animToTop() {
    if (!mounted) return;
    final position = innerNestedPositions.firstOrNull;
    if (position == null) return;
    if (position.hasPixels &&
        position.hasViewportDimension &&
        position.pixels >= position.viewportDimension * 7) {
      position.localJumpTo(0);
    } else if (outerController.hasClients &&
        outerController.positions.length == 1 &&
        outerController.position.hasPixels) {
      outerController.animateTo(
        outerController.offset,
        curve: Curves.easeInOut,
        duration: const Duration(milliseconds: 500),
      );
    }
  }
}
