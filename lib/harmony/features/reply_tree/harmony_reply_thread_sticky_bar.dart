import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Sticky progress & mode control bar for the HarmonyOS sub-reply thread sheet.
///
/// Faithfully ports `ReplyThreadStickyBar.ets` while adding:
/// - Live reading / full-fetch progress rail along the bottom edge;
/// - Optional parent context strip with a one-tap jump-to-parent pill;
/// - Dialogue mode switch pill alongside the DFS tree toggle and sort toggle.
class HarmonyReplyThreadStickyBar extends StatelessWidget {
  const HarmonyReplyThreadStickyBar({
    super.key,
    required this.totalCount,
    required this.loadedCount,
    required this.showReplyTree,
    this.isDialogueMode = false,
    this.canToggleDialogue = false,
    this.showLoadProgress = false,
    this.loadProgress = 0.0,
    this.readingProgress = 0.0,
    this.sortLabel = '按时间',
    this.parentContextName,
    this.parentContextDepth,
    required this.onTapTreeToggle,
    this.onTapDialogueToggle,
    this.onTapJumpToParent,
    required this.onTapSortToggle,
  });

  static const double baseHeight = 46.0;
  static const double parentStripHeight = 30.0;

  final int totalCount;
  final int loadedCount;
  final bool showReplyTree;
  final bool isDialogueMode;
  final bool canToggleDialogue;
  final bool showLoadProgress;
  final double loadProgress;
  final double readingProgress;
  final String sortLabel;
  final String? parentContextName;
  final int? parentContextDepth;
  final VoidCallback onTapTreeToggle;
  final VoidCallback? onTapDialogueToggle;
  final VoidCallback? onTapJumpToParent;
  final VoidCallback onTapSortToggle;

  bool get hasParentContext =>
      onTapJumpToParent != null ||
      (parentContextName != null && parentContextName!.isNotEmpty);

  double get preferredHeight =>
      hasParentContext ? baseHeight + parentStripHeight : baseHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;

    final clampedLoad = loadProgress.clamp(0.0, 1.0);
    final clampedReading = readingProgress.clamp(0.0, 1.0);
    final activeProgress = showLoadProgress ? clampedLoad : clampedReading;
    final readingPercent = (clampedReading * 100).round();

    final countText = isDialogueMode
        ? '对话共${NumUtils.numFormat(loadedCount)}条'
        : (totalCount >= 0
              ? '相关回复共${NumUtils.numFormat(totalCount)}条'
              : '相关回复');

    final sortDimmed = showReplyTree || isDialogueMode;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: HarmonySurfaceTokens.cardBg(isDark),
        border: Border(
          bottom: BorderSide(
            color: HarmonySurfaceTokens.divider(isDark),
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            height: baseHeight - 2.5,
            child: Padding(
              padding: const EdgeInsets.only(left: 14.0, right: 10.0),
              child: Row(
                children: <Widget>[
                  Flexible(
                    flex: 0,
                    child: Text(
                      countText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.0,
                        fontWeight: FontWeight.w600,
                        fontFeatures: HarmonyTypographyTokens.tabularFigures,
                        color: HarmonyTypographyTokens.primary(isDark),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  _buildTreeTogglePill(isDark: isDark, accent: accent),
                  if (isDialogueMode || canToggleDialogue) ...<Widget>[
                    const SizedBox(width: 6.0),
                    _buildDialoguePill(isDark: isDark, accent: accent),
                  ],
                  const SizedBox(width: 6.0),
                  Expanded(
                    child: _buildMiddleProgressStatus(
                      isDark: isDark,
                      readingPercent: readingPercent,
                    ),
                  ),
                  _buildSortToggle(isDark: isDark, dimmed: sortDimmed),
                ],
              ),
            ),
          ),
          if (hasParentContext)
            _buildParentContextStrip(isDark: isDark, accent: accent),
          _buildProgressRail(
            isDark: isDark,
            accent: accent,
            progress: activeProgress,
          ),
        ],
      ),
    );
  }

  Widget _buildTreeTogglePill({required bool isDark, required Color accent}) {
    final active = showReplyTree && !isDialogueMode;
    final fg = active ? accent : HarmonyTypographyTokens.secondary(isDark);
    return HarmonyPressable(
      onTap: onTapTreeToggle,
      pressedScale: HarmonyMotionTokens.pressScaleButton,
      semanticLabel: active ? '切换平铺列表视图' : '切换线程化树状视图',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: active
              ? HarmonySurfaceTokens.accentTint(accent, isDark)
              : HarmonySurfaceTokens.insetBg(isDark),
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusPill),
          ),
          border: Border.all(
            color: active
                ? HarmonySurfaceTokens.accentBorder(accent, isDark)
                : HarmonySurfaceTokens.cardBorder(isDark),
            width: 0.65,
          ),
        ),
        child: SizedBox(
          height: 26.0,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _treeBar(width: 11.0, left: 0.0, color: fg),
                    const SizedBox(height: 2.0),
                    _treeBar(width: 8.0, left: 3.0, color: fg),
                    const SizedBox(height: 2.0),
                    _treeBar(width: 6.0, left: 5.0, color: fg),
                  ],
                ),
                const SizedBox(width: 4.0),
                Text(
                  active ? '树状' : '线程',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _treeBar({
    required double width,
    required double left,
    required Color color,
  }) {
    return Padding(
      padding: EdgeInsets.only(left: left),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.all(Radius.circular(1.0)),
        ),
        child: SizedBox(width: width, height: 1.8),
      ),
    );
  }

  Widget _buildDialoguePill({required bool isDark, required Color accent}) {
    final active = isDialogueMode;
    final fg = active ? accent : HarmonyTypographyTokens.secondary(isDark);
    return HarmonyPressable(
      onTap: onTapDialogueToggle,
      pressedScale: HarmonyMotionTokens.pressScaleButton,
      semanticLabel: active ? '退出对话模式' : '切换对话模式',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: active
              ? HarmonySurfaceTokens.accentTint(accent, isDark)
              : HarmonySurfaceTokens.insetBg(isDark),
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusPill),
          ),
          border: Border.all(
            color: active
                ? HarmonySurfaceTokens.accentBorder(accent, isDark)
                : HarmonySurfaceTokens.cardBorder(isDark),
            width: 0.65,
          ),
        ),
        child: SizedBox(
          height: 26.0,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  active ? Icons.forum_rounded : Icons.forum_outlined,
                  size: 13.0,
                  color: fg,
                ),
                const SizedBox(width: 3.5),
                Text(
                  active ? '对话中' : '对话',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMiddleProgressStatus({
    required bool isDark,
    required int readingPercent,
  }) {
    if (showLoadProgress) {
      final safeTotal = totalCount > 0 ? totalCount : loadedCount;
      return Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 4.0),
          child: Text(
            '$loadedCount/$safeTotal',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontFeatures: HarmonyTypographyTokens.tabularFigures,
              color: HarmonyTypographyTokens.metadata(isDark),
            ),
          ),
        ),
      );
    }

    if (readingPercent > 0) {
      return Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 4.0),
          child: Text(
            '$readingPercent%',
            maxLines: 1,
            style: TextStyle(
              fontSize: 10.5,
              fontFeatures: HarmonyTypographyTokens.tabularFigures,
              color: HarmonyTypographyTokens.metadata(isDark),
            ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildSortToggle({required bool isDark, required bool dimmed}) {
    return Opacity(
      opacity: dimmed ? 0.55 : 1.0,
      child: HarmonyPressable(
        onTap: onTapSortToggle,
        pressedScale: HarmonyMotionTokens.pressScaleButton,
        semanticLabel: '切换排序方式',
        child: SizedBox(
          height: 28.0,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.sort_rounded,
                  size: 14.5,
                  color: dimmed
                      ? HarmonyTypographyTokens.metadata(isDark)
                      : HarmonyTypographyTokens.secondary(isDark),
                ),
                const SizedBox(width: 3.0),
                Text(
                  sortLabel,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: dimmed
                        ? HarmonyTypographyTokens.metadata(isDark)
                        : HarmonyTypographyTokens.secondary(isDark),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildParentContextStrip({
    required bool isDark,
    required Color accent,
  }) {
    final name = parentContextName?.trim() ?? '';
    final depthBadge = parentContextDepth != null && parentContextDepth! > 0
        ? 'L$parentContextDepth'
        : null;

    return SizedBox(
      height: parentStripHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14.0, 0.0, 10.0, 4.0),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.subdirectory_arrow_right_rounded,
              size: 14.0,
              color: HarmonyTypographyTokens.metadata(isDark),
            ),
            const SizedBox(width: 4.0),
            Expanded(
              child: Text(
                name.isNotEmpty ? '正在查看 @$name 的上下文' : '正在查看子评论分支',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: HarmonyTypographyTokens.secondary(isDark),
                ),
              ),
            ),
            if (depthBadge != null) ...<Widget>[
              const SizedBox(width: 6.0),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: HarmonySurfaceTokens.insetBg(isDark),
                  borderRadius: const BorderRadius.all(Radius.circular(6.0)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5.0,
                    vertical: 1.5,
                  ),
                  child: Text(
                    depthBadge,
                    style: TextStyle(
                      fontSize: 10.0,
                      fontWeight: FontWeight.w600,
                      fontFeatures: HarmonyTypographyTokens.tabularFigures,
                      color: HarmonyTypographyTokens.metadata(isDark),
                    ),
                  ),
                ),
              ),
            ],
            if (onTapJumpToParent != null) ...<Widget>[
              const SizedBox(width: 8.0),
              HarmonyPressable(
                onTap: onTapJumpToParent,
                pressedScale: HarmonyMotionTokens.pressScaleButton,
                semanticLabel: '跳转至父评论',
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: HarmonySurfaceTokens.accentTint(accent, isDark),
                    borderRadius: const BorderRadius.all(
                      Radius.circular(HarmonySurfaceTokens.radiusPill),
                    ),
                    border: Border.all(
                      color: HarmonySurfaceTokens.accentBorder(accent, isDark),
                      width: 0.6,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8.0,
                      vertical: 2.5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.north_rounded, size: 11.5, color: accent),
                        const SizedBox(width: 2.5),
                        Text(
                          '跳至父评论',
                          style: TextStyle(
                            fontSize: 11.0,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProgressRail({
    required bool isDark,
    required Color accent,
    required double progress,
  }) {
    final trackColor = isDark
        ? const Color(0x1EFFFFFF)
        : const Color(0x140F172A);
    return SizedBox(
      height: 2.5,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ColoredBox(color: trackColor),
          if (progress > 0.001)
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress.clamp(0.02, 1.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(2.0),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// [SliverPersistentHeaderDelegate] pinning [HarmonyReplyThreadStickyBar] at
/// the top of a [CustomScrollView].
class HarmonyReplyThreadStickyHeaderDelegate
    extends SliverPersistentHeaderDelegate {
  HarmonyReplyThreadStickyHeaderDelegate({required this.bar});

  final HarmonyReplyThreadStickyBar bar;

  @override
  double get minExtent => bar.preferredHeight;

  @override
  double get maxExtent => bar.preferredHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent, {
    double? childExtent,
  }) {
    return SizedBox(height: bar.preferredHeight, child: bar);
  }

  @override
  bool shouldRebuild(
    covariant HarmonyReplyThreadStickyHeaderDelegate oldDelegate,
  ) {
    return oldDelegate.bar.totalCount != bar.totalCount ||
        oldDelegate.bar.loadedCount != bar.loadedCount ||
        oldDelegate.bar.showReplyTree != bar.showReplyTree ||
        oldDelegate.bar.isDialogueMode != bar.isDialogueMode ||
        oldDelegate.bar.canToggleDialogue != bar.canToggleDialogue ||
        oldDelegate.bar.showLoadProgress != bar.showLoadProgress ||
        oldDelegate.bar.loadProgress != bar.loadProgress ||
        oldDelegate.bar.readingProgress != bar.readingProgress ||
        oldDelegate.bar.sortLabel != bar.sortLabel ||
        oldDelegate.bar.parentContextName != bar.parentContextName ||
        oldDelegate.bar.parentContextDepth != bar.parentContextDepth ||
        oldDelegate.bar.hasParentContext != bar.hasParentContext;
  }
}
