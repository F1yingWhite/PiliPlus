/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart'
    show RenderSliverSingleBoxAdapter, SliverGeometry;
import 'package:flutter/widgets.dart';

/// ref [SliverPersistentHeader]
class SliverPinnedHeader extends SingleChildRenderObjectWidget {
  const SliverPinnedHeader({
    super.key,
    required Widget super.child,
    this.backgroundColor,
  });

  final Color? backgroundColor;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderSliverPinnedHeader(backgroundColor: backgroundColor);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSliverPinnedHeader renderObject,
  ) {
    renderObject.backgroundColor = backgroundColor;
  }
}

class RenderSliverPinnedHeader extends RenderSliverSingleBoxAdapter {
  RenderSliverPinnedHeader({
    required Color? backgroundColor,
  }) : _backgroundColor = backgroundColor,
       _paint = backgroundColor != null
           ? (Paint()..color = backgroundColor)
           : null;

  Paint? _paint;
  Color? _backgroundColor;
  set backgroundColor(Color? value) {
    if (_backgroundColor == value) return;
    _backgroundColor = value;
    if (value != null) {
      (_paint ??= Paint()).color = value;
    } else {
      _paint = null;
    }
    if (_isPinned) markNeedsPaint();
  }

  bool _isPinned = false;

  @override
  void performLayout() {
    final constraints = this.constraints;
    child!.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    final double childExtent = child!.size.height;
    final double effectiveRemainingPaintExtent = math.max(
      0.0,
      constraints.remainingPaintExtent - math.max(0.0, constraints.overlap),
    );
    final double paintExtent = math.min(
      childExtent,
      effectiveRemainingPaintExtent,
    );
    final double layoutExtent = clampDouble(
      childExtent - constraints.scrollOffset,
      0.0,
      paintExtent,
    );
    _isPinned = constraints.overlap > 0.0 || constraints.scrollOffset > 0.0;
    geometry = SliverGeometry(
      scrollExtent: childExtent,
      paintOrigin: constraints.overlap,
      paintExtent: paintExtent,
      layoutExtent: layoutExtent,
      maxPaintExtent: childExtent,
      maxScrollObstructionExtent: childExtent,
      cacheExtent: calculateCacheOffset(constraints, from: 0.0, to: childExtent),
      hasVisualOverflow: false,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child != null && geometry!.visible) {
      if (_isPinned && _paint != null) {
        final size = child!.size;
        context.canvas.drawRect(
          Rect.fromLTWH(
            offset.dx,
            offset.dy - 2,
            size.width,
            size.height + 2,
          ),
          _paint!,
        );
      }
      context.paintChild(child!, offset);
    }
  }

  @override
  double childMainAxisPosition(RenderBox child) => 0.0;

  @override
  bool hitTestSelf({
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) => true;
}
