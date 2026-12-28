import 'dart:async' show Timer;
import 'dart:ui' show ImageFilter;

import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Navigation item model for [HarmonyFloatingDock].
@immutable
class HarmonyDockItem {
  const HarmonyDockItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int badgeCount;
}

/// Centered HarmonyOS 7 floating liquid-glass bottom dock ported from
/// `DockNavigation`, `DockSearchEntry`, and `TabBarItem` in `Index.ets`.
///
/// Exact geometry and visuals:
/// - Compact pill (`height: 56`, `width: min(280, rowWidth - 32)`, `radius: 28`)
/// - Bottom margin: `max(16, bottomInset)`
/// - Active pill capsule (`width: 86%`, `height: 44`, `accentTint`, `0.75px`
///   `accentBorder`, subtle accent glow shadow)
/// - Tap bounce animation (`0.78` dip for `30ms`, then spring `0.32, 0.68` back)
/// - Supports [sinkProgress] (`0..1`) to fade and drop `8vp` during video sink
class HarmonyFloatingDock extends StatefulWidget {
  const HarmonyFloatingDock({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.accentColor,
    this.glassEnabled,
    this.sinkProgress = 0.0,
    this.maxWidth = HarmonyLayoutTokens.dockMaxWidth,
  });

  final List<HarmonyDockItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final Color? accentColor;
  final bool? glassEnabled;

  /// Video transition sink progress (`0 = normal`, `1 = fully hidden`).
  final double sinkProgress;
  final double maxWidth;

  @override
  State<HarmonyFloatingDock> createState() => _HarmonyFloatingDockState();
}

class _HarmonyFloatingDockState extends State<HarmonyFloatingDock> {
  int? _bouncingIndex;
  Timer? _bounceTimer;

  @override
  void dispose() {
    _bounceTimer?.cancel();
    super.dispose();
  }

  void _handleTap(int index) {
    if (index != widget.currentIndex &&
        !HarmonyMotionTokens.isReduced(context)) {
      _bounceTimer?.cancel();
      setState(() => _bouncingIndex = index);
      _bounceTimer = Timer(HarmonyMotionTokens.tabTapBounceHold, () {
        if (!mounted) return;
        setState(() => _bouncingIndex = null);
      });
    }
    widget.onTap(index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = widget.accentColor ?? theme.colorScheme.primary;
    final glassOn = widget.glassEnabled ?? HarmonyPlatform.glassEnabled.value;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final sink = widget.sinkProgress.clamp(0.0, 1.0);
    final bottomMargin = bottomInset > HarmonyLayoutTokens.dockBottomMinMargin
        ? bottomInset
        : HarmonyLayoutTokens.dockBottomMinMargin;

    return IgnorePointer(
      ignoring: sink >= 0.95,
      child: Opacity(
        opacity: (1.0 - sink).clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0.0, sink * HarmonyMotionTokens.sinkDockTranslateY),
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomMargin),
            child: LayoutBuilder(
              builder: (BuildContext ctx, BoxConstraints constraints) {
                final available =
                    constraints.maxWidth -
                    HarmonyLayoutTokens.dockHorizontalMargin;
                final barWidth = available <= 0.0
                    ? widget.maxWidth
                    : (available < widget.maxWidth
                          ? available
                          : widget.maxWidth);
                const barHeight = HarmonyLayoutTokens.dockBarHeight;
                final pillRadius = BorderRadius.circular(barHeight / 2.0);

                final borderColor = glassOn
                    ? HarmonySurfaceTokens.glassBorder(isDark)
                    : HarmonySurfaceTokens.cardBorder(isDark);

                final rowContent = Row(
                  children: <Widget>[
                    for (int i = 0; i < widget.items.length; i++)
                      Expanded(
                        child: _HarmonyDockTabItem(
                          item: widget.items[i],
                          selected: i == widget.currentIndex,
                          bouncing: i == _bouncingIndex,
                          isDark: isDark,
                          accent: accent,
                          onTap: () => _handleTap(i),
                        ),
                      ),
                  ],
                );

                Widget capsule;
                if (glassOn) {
                  capsule = ClipRRect(
                    borderRadius: pillRadius,
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: HarmonySurfaceTokens.dockBlurSigma,
                        sigmaY: HarmonySurfaceTokens.dockBlurSigma,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: HarmonySurfaceTokens.glassBg(
                            isDark,
                          ).withValues(alpha: isDark ? 0.72 : 0.78),
                          borderRadius: pillRadius,
                          border: Border.all(color: borderColor, width: 0.75),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors:
                                HarmonySurfaceTokens.glassTopHighlightColors(
                                  isDark,
                                  isDock: true,
                                ),
                            stops: HarmonySurfaceTokens.glassTopHighlightStops,
                          ),
                        ),
                        child: rowContent,
                      ),
                    ),
                  );
                } else {
                  capsule = DecoratedBox(
                    decoration: BoxDecoration(
                      color: HarmonySurfaceTokens.elevatedBg(isDark),
                      borderRadius: pillRadius,
                      border: Border.all(color: borderColor, width: 0.75),
                    ),
                    child: rowContent,
                  );
                }

                return Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: pillRadius,
                      boxShadow: HarmonySurfaceTokens.floatingShadow(isDark),
                    ),
                    child: SizedBox(
                      width: barWidth,
                      height: barHeight,
                      child: capsule,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _HarmonyDockTabItem extends StatelessWidget {
  const _HarmonyDockTabItem({
    required this.item,
    required this.selected,
    required this.bouncing,
    required this.isDark,
    required this.accent,
    required this.onTap,
  });

  final HarmonyDockItem item;
  final bool selected;
  final bool bouncing;
  final bool isDark;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduced = HarmonyMotionTokens.isReduced(context);
    final contentDuration = HarmonyMotionTokens.duration(
      HarmonyMotionTokens.content,
      reduced: reduced,
    );
    final contentCurve = HarmonyMotionTokens.pressCurve(reduced: reduced);
    final iconBounceDuration = HarmonyMotionTokens.duration(
      HarmonyMotionTokens.navigation,
      reduced: reduced,
    );
    final iconBounceCurve = reduced
        ? Curves.linear
        : HarmonyMotionTokens.tabBounceCurve;

    final inactiveColor = isDark
        ? const Color(0xFF9AA3B2)
        : const Color(0xFF525866);
    final selectedLabelColor = isDark
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF111827);

    return HarmonyPressable(
      onTap: onTap,
      pressedScale: HarmonyMotionTokens.pressScaleDockItem,
      pressedOpacity: HarmonyMotionTokens.pressOpacity,
      semanticLabel: item.label,
      child: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            // Luminous accent selection pill (86% width, 44vp height)
            FractionallySizedBox(
              widthFactor: 0.86,
              child: AnimatedOpacity(
                opacity: selected ? 1.0 : 0.0,
                duration: contentDuration,
                curve: contentCurve,
                child: AnimatedScale(
                  scale: selected
                      ? 1.0
                      : HarmonyMotionTokens.pressScale(0.86, reduced: reduced),
                  duration: contentDuration,
                  curve: contentCurve,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: HarmonySurfaceTokens.accentTint(accent, isDark),
                      borderRadius: const BorderRadius.all(
                        Radius.circular(HarmonySurfaceTokens.radiusPill),
                      ),
                      border: Border.all(
                        width: 0.75,
                        color: HarmonySurfaceTokens.accentBorder(
                          accent,
                          isDark,
                        ),
                      ),
                      boxShadow: selected
                          ? <BoxShadow>[
                              BoxShadow(
                                blurRadius: 10.0,
                                color: HarmonyColorUtil.withByteAlpha(
                                  accent,
                                  isDark ? 0x33 : 0x1F,
                                ),
                                offset: const Offset(0.0, 2.0),
                              ),
                            ]
                          : const <BoxShadow>[],
                    ),
                    child: const SizedBox(height: 44.0),
                  ),
                ),
              ),
            ),

            // Icon + label column
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    AnimatedScale(
                      scale: bouncing
                          ? HarmonyMotionTokens.tabTapBounceScale
                          : 1.0,
                      duration: iconBounceDuration,
                      curve: iconBounceCurve,
                      child: Icon(
                        selected ? item.selectedIcon : item.icon,
                        size: 23.0,
                        color: selected ? accent : inactiveColor,
                      ),
                    ),
                    if (item.badgeCount > 0)
                      Positioned(
                        right: -6.0,
                        top: -3.0,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: HarmonyColorUtil.danger,
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox(width: 7.0, height: 7.0),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2.0),
                AnimatedDefaultTextStyle(
                  duration: contentDuration,
                  curve: contentCurve,
                  style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 0.2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? selectedLabelColor : inactiveColor,
                    height: 1.15,
                  ),
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
