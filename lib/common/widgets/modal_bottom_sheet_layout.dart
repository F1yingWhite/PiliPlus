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

import 'package:PiliPlus/utils/extension/size_ext.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/widgets.dart';

class ModalBottomSheetLayout extends SingleChildRenderObjectWidget {
  const ModalBottomSheetLayout.width({
    super.key,
    required Widget super.child,
  }) : adjustHeight = false;

  const ModalBottomSheetLayout.all({
    super.key,
    required Widget super.child,
  }) : adjustHeight = true;

  final bool adjustHeight;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderModalBottomSheetLayout(adjustHeight: adjustHeight);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderObject renderObject,
  ) {
    (renderObject as _RenderModalBottomSheetLayout).adjustHeight = adjustHeight;
  }
}

class _RenderModalBottomSheetLayout extends RenderProxyBox {
  _RenderModalBottomSheetLayout({
    required this._adjustHeight,
  });

  bool _adjustHeight;
  bool get adjustHeight => _adjustHeight;
  set adjustHeight(bool value) {
    if (_adjustHeight == value) return;
    _adjustHeight = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final biggest = constraints.biggest;
    final shortestSide = biggest.shortestSide;
    final childWidth = math.min(_kMaxWidth, shortestSide);
    if (_adjustHeight) {
      final height = shortestSide < _kMobileWidth && !biggest.isPortrait
          ? biggest.height
          : biggest.height * _kHeightRatio;
      final childSize = Size(childWidth, height);
      child!.layout(BoxConstraints.tight(childSize));
      size = constraints.constrain(childSize);
    } else {
      final childSize =
          (child!..layout(
                constraints.copyWith(
                  minWidth: math.min(constraints.minWidth, childWidth),
                  maxWidth: childWidth,
                ),
                parentUsesSize: true,
              ))
              .size;
      size = constraints.constrain(childSize);
    }
  }
}

const _kHeightRatio = 0.7;
const _kMaxWidth = 640.0;
const _kMobileWidth = 640.0;
