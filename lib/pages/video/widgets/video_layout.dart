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

// ignore_for_file: library_private_types_in_public_api

import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, RenderObjectVisitor;
import 'package:flutter/widgets.dart';

enum _VideoType { appBar, player, body, intro }

class VideoLayout
    extends SlottedMultiChildRenderObjectWidget<_VideoType, RenderBox> {
  const VideoLayout({
    super.key,
    required this.layoutType,

    required this.appBar,
    required this.player,
    required this.body,
    required this.intro,

    required this.padding,
    required this.isPortrait,
    required this.isFullScreen,
  });

  final VideoLayoutType layoutType;

  final Widget? appBar;
  final Widget player;
  final Widget body;
  final Widget? intro;

  final EdgeInsets padding;
  final bool isPortrait;
  final bool isFullScreen;

  @override
  Iterable<_VideoType> get slots => _VideoType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .appBar => appBar,
    .player => player,
    .body => body,
    .intro => intro,
  };

  @override
  _RenderVideoLayout createRenderObject(BuildContext context) {
    return _RenderVideoLayout(
      layoutType: layoutType,
      padding: padding,
      isPortrait: isPortrait,
      isFullScreen: isFullScreen,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVideoLayout renderObject,
  ) {
    renderObject
      ..layoutType = layoutType
      ..padding = padding
      ..isPortrait = isPortrait
      ..isFullScreen = isFullScreen;
  }
}

class _RenderVideoLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_VideoType, RenderBox> {
  RenderBox? get appBar => childForSlot(.appBar);
  RenderBox get player => childForSlot(.player)!;
  RenderBox get body => childForSlot(.body)!;
  RenderBox? get intro => childForSlot(.intro);

  _RenderVideoLayout({
    required this._layoutType,
    required this._padding,
    required this._isPortrait,
    required this._isFullScreen,
  });

  VideoLayoutType _layoutType;
  set layoutType(VideoLayoutType value) {
    if (_layoutType == value) return;
    _layoutType = value;
    markNeedsLayout();
  }

  EdgeInsets _padding;
  EdgeInsets get padding => _padding;
  set padding(EdgeInsets value) {
    if (_padding == value) return;
    _padding = value;
    markNeedsLayout();
  }

  bool _isPortrait;
  bool get isPortrait => _isPortrait;
  set isPortrait(bool value) {
    if (_isPortrait == value) return;
    _isPortrait = value;
    markNeedsLayout();
  }

  bool _isFullScreen;
  bool get isFullScreen => _isFullScreen;
  set isFullScreen(bool value) {
    if (_isFullScreen == value) return;
    _isFullScreen = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    size = constraints.biggest;

    Size appBarSize = .zero;
    final appBar = this.appBar;
    if (appBar != null) {
      appBarSize = Size(maxWidth, isFullScreen ? 0.0 : padding.top);
      appBar.layout(BoxConstraints.tight(appBarSize));
      setOffset(appBar, .zero);
    }

    switch (_layoutType) {
      case .V:
        throw ArgumentError();

      case .HLV:
        double playerWidth, playerHeight, bodyWidth;
        if (isFullScreen) {
          playerWidth = maxWidth;
          playerHeight = maxHeight;
          bodyWidth = 0.0;
        } else {
          playerHeight = math.max(
            0.0,
            maxHeight - appBarSize.height - padding.bottom,
          );
          playerWidth = math.min(
            maxWidth,
            playerHeight / Style.aspectRatio16x9,
          );
          bodyWidth = math.max(
            0.0,
            (maxWidth - playerWidth - padding.horizontal) / 2,
          );
        }
        final player = this.player;
        final playerSize = Size(
          math.max(0.0, playerWidth),
          math.max(0.0, playerHeight),
        );
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(
          player,
          Offset(
            isFullScreen ? 0.0 : (maxWidth - playerWidth) / 2,
            appBarSize.height,
          ),
        );

        if (!isFullScreen) {
          final intro = this.intro;
          final dy = appBarSize.height;
          final bodyHeight = math.max(0.0, maxHeight - dy);
          if (intro != null) {
            final introSize = Size(bodyWidth, bodyHeight);
            intro.layout(BoxConstraints.tight(introSize));
            setOffset(intro, Offset(padding.left, dy));
          }

          final body = this.body;
          final bodySize = Size(bodyWidth, bodyHeight);
          body.layout(BoxConstraints.tight(bodySize));
          setOffset(body, Offset(maxWidth - padding.right - bodyWidth, dy));
        }

      case .HLH:
        double playerWidth, playerHeight, rightWidth;
        if (isFullScreen) {
          playerWidth = maxWidth;
          playerHeight = maxHeight;
          rightWidth = 0.0;
        } else {
          playerWidth = maxWidth > 0
              ? clampDouble(maxHeight / maxWidth * 1.08, 0.5, 0.7) * maxWidth
              : 0.0;
          rightWidth = math.max(0.0, maxWidth - playerWidth);
          if (maxWidth >= 720) {
            rightWidth = clampDouble(rightWidth, 360, 425);
            playerWidth = math.max(0.0, maxWidth - rightWidth);
          }
          playerHeight = math.min(
            math.max(0.0, maxHeight - appBarSize.height - padding.bottom),
            math.max(0.0, playerWidth - padding.left) / Style.aspectRatio16x9,
          );
        }

        final player = this.player;
        final playerContentWidth = isFullScreen
            ? math.max(0.0, playerWidth)
            : math.max(0.0, playerWidth - padding.left);
        final playerSize = Size(
          playerContentWidth,
          math.max(0.0, playerHeight),
        );
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(
          player,
          Offset(isFullScreen ? 0.0 : padding.left, appBarSize.height),
        );

        if (!isFullScreen) {
          final intro = this.intro;
          if (intro != null) {
            final dy = appBarSize.height + playerHeight;
            final introSize = Size(
              playerContentWidth,
              math.max(0.0, maxHeight - dy),
            );
            intro.layout(BoxConstraints.tight(introSize));
            setOffset(intro, Offset(padding.left, dy));
          }

          final body = this.body;
          final bodySize = Size(
            math.max(0.0, rightWidth - padding.right),
            math.max(0.0, maxHeight - appBarSize.height),
          );
          body.layout(BoxConstraints.tight(bodySize));
          setOffset(body, Offset(playerWidth, appBarSize.height));
        }

      case .HS:
        double playerWidth, playerHeight, bottomHeight;
        if (isFullScreen) {
          playerWidth = maxWidth;
          playerHeight = maxHeight;
          bottomHeight = 0.0;
        } else {
          playerWidth = maxWidth;
          playerHeight = clampDouble(
            maxWidth / Style.aspectRatio16x9,
            maxHeight * 0.35,
            maxHeight * 0.55,
          );
          bottomHeight = math.max(
            0.0,
            maxHeight - playerHeight - appBarSize.height,
          );
        }

        final player = this.player;
        final playerSize = Size(
          math.max(0.0, playerWidth),
          math.max(0.0, playerHeight),
        );
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(player, Offset(0.0, appBarSize.height));

        if (!isFullScreen) {
          final bodyWidth = math.max(0.0, maxWidth - padding.horizontal);
          final dy = appBarSize.height + playerHeight;
          final bodySize = Size(bodyWidth, bottomHeight);
          final body = this.body..layout(BoxConstraints.tight(bodySize));
          setOffset(
            body,
            Offset(padding.left, dy),
          );
        }

      case .SH || .SV:
        double playerWidth, playerHeight, rightWidth;
        if (isFullScreen) {
          playerWidth = maxWidth;
          playerHeight = maxHeight;
          rightWidth = 0.0;
        } else {
          playerHeight = math.max(
            0.0,
            maxHeight - appBarSize.height - padding.bottom,
          );
          playerWidth =
              padding.left +
              (_layoutType == .SH
                  ? playerHeight * Style.aspectRatio16x9
                  : playerHeight / Style.aspectRatio16x9);
          if (_layoutType == .SH) {
            final minRightWidth = math.min(
              maxWidth * 0.32,
              300.0 + padding.right,
            );
            playerWidth = math.min(
              playerWidth,
              math.max(0.0, maxWidth - minRightWidth),
            );
          }
          rightWidth = math.max(0.0, maxWidth - playerWidth);
        }
        final player = this.player;
        final playerSize = Size(
          math.max(0.0, isFullScreen ? playerWidth : playerWidth - padding.left),
          math.max(0.0, playerHeight),
        );
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(
          player,
          Offset(isFullScreen ? 0.0 : padding.left, appBarSize.height),
        );

        if (!isFullScreen) {
          final body = this.body;
          final bodySize = Size(
            math.max(0.0, rightWidth - padding.right),
            math.max(0.0, maxHeight - appBarSize.height),
          );
          body.layout(BoxConstraints.tight(bodySize));
          setOffset(body, Offset(playerWidth, appBarSize.height));
        }
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(player);
    doPaint(appBar);
    if (!_isFullScreen) {
      doPaint(body);
      doPaint(intro);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_isFullScreen) {
      return onHitTest(player, result, position: position);
    } else {
      for (final child in children) {
        final isHit = onHitTest(child, result, position: position);
        if (isHit) return true;
      }
    }
    return false;
  }

  @override
  void visitChildren(RenderObjectVisitor visitor) {
    if (_isFullScreen) {
      visitor(player);
      final appBar = this.appBar;
      if (appBar != null) visitor(appBar);
    } else {
      children.forEach(visitor);
    }
  }
}
