import 'dart:math' as math;

import 'package:PiliPlus/harmony/features/reply_tree/harmony_reply_tree.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

/// Geometry and 7-color cycling depth palette ported from `ReplyThreadGuides.ets`
/// and harmonized with `HarmonySurfaceTokens` / `HarmonyTypographyTokens`.
abstract final class HarmonyReplyThreadGuideTokens {
  static const List<Color> lightColors = <Color>[
    Color(0xFFFF5252),
    Color(0xFFFFAB40),
    Color(0xFFE6C200),
    Color(0xFF2ECC71),
    Color(0xFF00BCD4),
    Color(0xFF448AFF),
    Color(0xFFBA68C8),
  ];

  static const List<Color> darkColors = <Color>[
    Color(0xFFB71C1C),
    Color(0xFFE65100),
    Color(0xFFF9A825),
    Color(0xFF1B5E20),
    Color(0xFF006064),
    Color(0xFF0D47A1),
    Color(0xFF4A148C),
  ];

  /// Horizontal width per indentation column.
  static const double indentStep = 14.0;

  /// Base left margin for top-level (depth 0) sub-replies.
  static const double baseGutter = 12.0;

  /// Stroke width of continuous ancestor rails and rounded L-branch connectors.
  static const double railStrokeWidth = 1.6;

  /// Stroke width of the active node's vertical depth accent indicator.
  static const double accentBarWidth = 3.0;

  /// Radius of the rounded elbow on L-shaped branch connectors.
  static const double branchCornerRadius = 7.5;

  /// Default vertical anchor matching the avatar / header centerline.
  static const double defaultBranchAnchorY = 24.0;

  /// Diameter of the subtle 55%-opacity ancestor locator dots at depths 3, 6, 9.
  static const double ancestorDotRadius = 2.5;

  /// Maximum visual depth before indent caps (`PILI_THREAD_MAX_VISUAL_DEPTH`).
  static const int maxVisualDepth = kHarmonyReplyMaxVisualDepth;

  static int visualDepth(int treeDepth) =>
      treeDepth.clamp(0, maxVisualDepth).toInt();

  /// Total left indentation reserved for guides at [treeDepth].
  static double indentWidth(int treeDepth) =>
      baseGutter + visualDepth(treeDepth) * indentStep;

  /// Center x-coordinate of ancestor rail column [column] (`0`-based).
  static double columnCenterX(int column) =>
      baseGutter * 0.5 + column * indentStep;

  /// Cycling depth accent color matching `piliThreadDepthColor` in `ReplyThreadGuides.ets`.
  static Color depthColor(int treeDepth, {required bool isDark}) {
    final palette = isDark ? darkColors : lightColors;
    final idx = math.max(0, treeDepth) % palette.length;
    return palette[idx];
  }

  /// Soft editorial rail tint blending the depth color with [HarmonySurfaceTokens.divider].
  static Color railColorForDepth(int treeDepth, {required bool isDark}) {
    final depthAccent = depthColor(treeDepth, isDark: isDark);
    final baseLine = isDark ? const Color(0xFF3A3F4B) : const Color(0xFFCBD5E1);
    return Color.lerp(baseLine, depthAccent, isDark ? 0.42 : 0.34)!;
  }
}

/// Crisp [CustomPainter] rendering continuous vertical rail lines for ancestor
/// columns (`ancestorHasNext`), 55%-opacity milestone dots at every 3rd depth,
/// and rounded L-shaped branch connectors for nested reply rows.
class HarmonyReplyThreadGuidesPainter extends CustomPainter {
  const HarmonyReplyThreadGuidesPainter({
    required this.treeDepth,
    required this.ancestorHasNext,
    required this.hasNextSibling,
    required this.hasChildren,
    required this.collapsed,
    required this.isDark,
    required this.accentColor,
    this.branchAnchorY = HarmonyReplyThreadGuideTokens.defaultBranchAnchorY,
    this.showBottomDivider = false,
  });

  final int treeDepth;
  final List<bool> ancestorHasNext;
  final bool hasNextSibling;
  final bool hasChildren;
  final bool collapsed;
  final bool isDark;
  final Color accentColor;
  final double branchAnchorY;
  final bool showBottomDivider;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height <= 0.0 || size.width <= 0.0) return;

    final effectiveDepth = HarmonyReplyThreadGuideTokens.visualDepth(treeDepth);
    final double anchorY = branchAnchorY
        .clamp(12.0, math.max(12.0, size.height - 10.0))
        .toDouble();
    final railPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = HarmonyReplyThreadGuideTokens.railStrokeWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    // 1. Continuous vertical rails for ancestor columns that have a following sibling.
    for (var col = 0; col < effectiveDepth; col++) {
      final hasContinuation = col < ancestorHasNext.length
          ? ancestorHasNext[col]
          : false;
      if (!hasContinuation) continue;
      // The immediate parent column (`effectiveDepth - 1`) is drawn together
      // with the L-shaped branch connector below so the elbow never doubles up.
      if (col == effectiveDepth - 1) continue;

      final x = HarmonyReplyThreadGuideTokens.columnCenterX(col);
      railPaint.color = HarmonyReplyThreadGuideTokens.railColorForDepth(
        col,
        isDark: isDark,
      );
      canvas.drawLine(Offset(x, 0.0), Offset(x, size.height), railPaint);
    }

    // 2. Subtle 55%-opacity ancestor locator dots at k = 3, 6, ... (from ReplyThreadGuides.ets).
    if (effectiveDepth > 3) {
      final dotPaint = Paint()
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      final midY = size.height * 0.5;
      for (var k = 3; k < effectiveDepth; k += 3) {
        final dotX = HarmonyReplyThreadGuideTokens.columnCenterX(k);
        dotPaint.color = HarmonyReplyThreadGuideTokens.depthColor(
          k,
          isDark: isDark,
        ).withValues(alpha: 0.55);
        canvas.drawCircle(
          Offset(dotX, midY),
          HarmonyReplyThreadGuideTokens.ancestorDotRadius,
          dotPaint,
        );
      }
    }

    // 3. Current node depth bar & rounded L-shaped branch connector.
    final currentColor = HarmonyReplyThreadGuideTokens.depthColor(
      treeDepth,
      isDark: isDark,
    );

    if (effectiveDepth == 0) {
      // Top-level sub-reply: rounded 3px vertical depth accent bar + optional
      // downward stem when expanded children follow immediately below.
      final barX = HarmonyReplyThreadGuideTokens.columnCenterX(0);
      const topY = 10.0;
      final bottomY = math.max(topY + 12.0, size.height - 10.0);

      if (hasChildren && !collapsed) {
        railPaint.color = HarmonyReplyThreadGuideTokens.railColorForDepth(
          0,
          isDark: isDark,
        );
        canvas.drawLine(
          Offset(barX, anchorY),
          Offset(barX, size.height),
          railPaint,
        );
      }

      final accentBarPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = HarmonyReplyThreadGuideTokens.accentBarWidth
        ..strokeCap = StrokeCap.round
        ..color = collapsed ? accentColor : currentColor
        ..isAntiAlias = true;
      canvas.drawLine(
        Offset(barX, topY),
        Offset(barX, bottomY),
        accentBarPaint,
      );
    } else {
      // Nested sub-reply (`effectiveDepth >= 1`):
      // Rounded L-shaped branch coming down from parent column into `anchorY`
      // and curving smoothly right toward the reply content.
      final parentCol = effectiveDepth - 1;
      final parentX = HarmonyReplyThreadGuideTokens.columnCenterX(parentCol);
      final branchEndX =
          HarmonyReplyThreadGuideTokens.indentWidth(effectiveDepth) - 3.5;
      final maxCorner = math.min(
        HarmonyReplyThreadGuideTokens.branchCornerRadius,
        math.min(anchorY, math.max(2.0, (branchEndX - parentX) * 0.65)),
      );

      final parentRailColor = HarmonyReplyThreadGuideTokens.railColorForDepth(
        parentCol,
        isDark: isDark,
      );
      railPaint.color = parentRailColor;

      // Vertical continuation below the branch elbow when this node has a next sibling
      // OR when the parent column itself continues down to a later sibling.
      final parentContinues =
          hasNextSibling ||
          (parentCol < ancestorHasNext.length && ancestorHasNext[parentCol]);
      if (parentContinues) {
        canvas.drawLine(
          Offset(parentX, math.max(0.0, anchorY - maxCorner)),
          Offset(parentX, size.height),
          railPaint,
        );
      }

      // Rounded L-shaped branch connector path.
      final branchPath = Path()
        ..moveTo(parentX, 0.0)
        ..lineTo(parentX, math.max(0.0, anchorY - maxCorner))
        ..quadraticBezierTo(parentX, anchorY, parentX + maxCorner, anchorY)
        ..lineTo(branchEndX, anchorY);

      final branchPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = HarmonyReplyThreadGuideTokens.railStrokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Color.lerp(parentRailColor, currentColor, 0.45)!
        ..isAntiAlias = true;
      canvas.drawPath(branchPath, branchPaint);

      // Child continuation stem beneath this nested node when it has expanded children.
      if (hasChildren && !collapsed) {
        final selfColX = HarmonyReplyThreadGuideTokens.columnCenterX(
          effectiveDepth,
        );
        final stemX = math.min(selfColX, branchEndX);
        railPaint.color = HarmonyReplyThreadGuideTokens.railColorForDepth(
          effectiveDepth,
          isDark: isDark,
        );
        canvas.drawLine(
          Offset(stemX, anchorY + 4.0),
          Offset(stemX, size.height),
          railPaint,
        );
      }

      // Crisp depth accent dot at the branch tip (glows with theme accent when collapsed).
      final tipPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = collapsed ? accentColor : currentColor
        ..isAntiAlias = true;
      canvas.drawCircle(
        Offset(branchEndX, anchorY),
        collapsed ? 3.2 : 2.3,
        tipPaint,
      );
    }

    // 4. Optional editorial hairline divider aligned with the content start.
    if (showBottomDivider) {
      final dividerPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5
        ..color = HarmonySurfaceTokens.divider(isDark);
      final startX = HarmonyReplyThreadGuideTokens.indentWidth(effectiveDepth);
      final y = size.height - 0.25;
      canvas.drawLine(Offset(startX, y), Offset(size.width, y), dividerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant HarmonyReplyThreadGuidesPainter oldDelegate) {
    return oldDelegate.treeDepth != treeDepth ||
        oldDelegate.hasNextSibling != hasNextSibling ||
        oldDelegate.hasChildren != hasChildren ||
        oldDelegate.collapsed != collapsed ||
        oldDelegate.isDark != isDark ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.branchAnchorY != branchAnchorY ||
        oldDelegate.showBottomDivider != showBottomDivider ||
        !listEquals(oldDelegate.ancestorHasNext, ancestorHasNext);
  }
}

/// Interactive HarmonyOS thread guide container that paints continuous vertical
/// ancestor rails and rounded L-shaped branch connectors around [child] (or
/// renders standalone when [child] is omitted) with single-pass layout.
///
/// Tapping the left guide rail hotzone triggers [onTapGuide] when [collapsible]
/// is `true` to collapse or expand the reply's subtree.
class HarmonyReplyThreadGuides extends StatelessWidget {
  const HarmonyReplyThreadGuides({
    super.key,
    this.meta,
    this.treeDepth,
    this.ancestorHasNext,
    this.hasNextSibling,
    this.hasChildren,
    this.collapsed,
    this.collapsible = false,
    this.onTapGuide,
    this.branchAnchorY = HarmonyReplyThreadGuideTokens.defaultBranchAnchorY,
    this.showBottomDivider = false,
    this.minStandaloneHeight = 48.0,
    this.child,
  });

  /// Optional precomputed [HarmonyReplyTreeMeta]; individual fields override it if set.
  final HarmonyReplyTreeMeta? meta;
  final int? treeDepth;
  final List<bool>? ancestorHasNext;
  final bool? hasNextSibling;
  final bool? hasChildren;
  final bool? collapsed;

  /// Enables tap-to-collapse hit testing along the guide gutter.
  final bool collapsible;
  final VoidCallback? onTapGuide;
  final double branchAnchorY;
  final bool showBottomDivider;
  final double minStandaloneHeight;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = theme.colorScheme.primary;

    final resolvedDepth = treeDepth ?? meta?.treeDepth ?? 0;
    final resolvedAncestors =
        ancestorHasNext ?? meta?.ancestorHasNext ?? const <bool>[];
    final resolvedHasNext = hasNextSibling ?? meta?.hasNextSibling ?? false;
    final resolvedHasChildren = hasChildren ?? meta?.hasChildren ?? false;
    final resolvedCollapsed = collapsed ?? meta?.collapsed ?? false;
    final indent = HarmonyReplyThreadGuideTokens.indentWidth(resolvedDepth);

    final painter = HarmonyReplyThreadGuidesPainter(
      treeDepth: resolvedDepth,
      ancestorHasNext: resolvedAncestors,
      hasNextSibling: resolvedHasNext,
      hasChildren: resolvedHasChildren,
      collapsed: resolvedCollapsed,
      isDark: isDark,
      accentColor: accentColor,
      branchAnchorY: branchAnchorY,
      showBottomDivider: showBottomDivider,
    );

    final canTap = collapsible && onTapGuide != null;
    final semanticLabel = canTap
        ? (resolvedCollapsed ? '展开子回复' : '折叠子回复')
        : '第${HarmonyReplyThreadGuideTokens.visualDepth(resolvedDepth) + 1}层回复';

    if (child == null) {
      Widget box = CustomPaint(
        painter: painter,
        size: Size(indent, minStandaloneHeight),
      );
      if (canTap) {
        box = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTapGuide,
          child: box,
        );
      }
      return Semantics(button: canTap, label: semanticLabel, child: box);
    }

    final paintedRow = CustomPaint(
      painter: painter,
      child: Padding(
        padding: EdgeInsets.only(left: indent),
        child: child,
      ),
    );

    if (!canTap) {
      return paintedRow;
    }

    return Stack(
      children: <Widget>[
        paintedRow,
        Positioned(
          left: 0.0,
          top: 0.0,
          bottom: 0.0,
          width: indent + 6.0,
          child: Semantics(
            button: true,
            label: semanticLabel,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapGuide,
            ),
          ),
        ),
      ],
    );
  }
}
