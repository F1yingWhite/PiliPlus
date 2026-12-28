import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/harmony/adapters/harmony_video_adapter.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Custom `20 x 3` rounded HarmonyOS accent pill tab indicator ported from
/// `DetailTabBar` in `biliharmony`'s `VideoDetail.ets`.
///
/// Reusable both inside [HarmonyVideoToolbar] and in `TabBarThemeData.indicator`
/// so upstream PiliPlus `TabBar` instances automatically inherit the exact
/// HarmonyOS pill indicator without Material 3's default underline or pink box.
class HarmonyTabPillIndicator extends Decoration {
  const HarmonyTabPillIndicator({
    required this.color,
    this.width = 20.0,
    this.height = 3.0,
    this.bottomOffset = 2.0,
  });

  final Color color;
  final double width;
  final double height;
  final double bottomOffset;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) {
    return _HarmonyTabPillPainter(
      color: color,
      width: width,
      height: height,
      bottomOffset: bottomOffset,
    );
  }
}

class _HarmonyTabPillPainter extends BoxPainter {
  _HarmonyTabPillPainter({
    required this.color,
    required this.width,
    required this.height,
    required this.bottomOffset,
  });

  final Color color;
  final double width;
  final double height;
  final double bottomOffset;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.width <= 0.0 || size.height <= 0.0) {
      return;
    }
    final effectiveWidth = math.min(width, size.width);
    final left = offset.dx + (size.width - effectiveWidth) / 2.0;
    final top = offset.dy + size.height - height - bottomOffset;
    final rect = Rect.fromLTWH(left, top, effectiveWidth, height);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(height / 2.0));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawRRect(rrect, paint);
  }
}

/// Editorial HarmonyOS video detail toolbar ported faithfully from
/// `DetailToolbar` & `DetailTabBar` in `biliharmony`'s `VideoDetail.ets`.
///
/// Design details:
/// - Transparent `"简介"` / `"评论 (count)"` editorial tabs with ZERO Material 3
///   pink click box (`NoSplash` + transparent press fade `0.62` opacity)
/// - Continuous `20 x 3` rounded accent pill indicator tracking `TabController`
///   swipe position (or smooth index transitions when used standalone)
/// - Tabular numeric reply-count capsule badge (`accentTint` when active,
///   `insetBg` when inactive)
/// - Optional `"无痕"` history-paused badge
/// - Compact danmaku-send capsule on the right (`点我发弹幕` + hairline divider +
///   toggle icon) that smoothly collapses to a `40vp` icon pill when danmaku is
///   disabled and gracefully hides the hint text on narrow split screens
/// - Crisp `0.5px` bottom hairline divider using [HarmonySurfaceTokens.divider]
class HarmonyVideoToolbar extends StatefulWidget {
  const HarmonyVideoToolbar({
    super.key,
    this.adapter,
    this.tabController,
    this.tabs,
    this.selectedIndex,
    this.replyCount,
    this.danmakuEnabled,
    this.showDanmakuControls = true,
    this.showIncognitoBadge,
    this.showDragHandle = false,
    this.needIndicator = true,
    this.preferNestedAnimToTop = false,
    this.backgroundColor,
    this.accentColor,
    this.onTabTap,
    this.onSendDanmaku,
    this.onToggleDanmaku,
  });

  static const double toolbarHeight = 44.0;
  static const double dragHandleHeight = 10.0;
  static const double _pillWidth = 20.0;
  static const double _pillHeight = 3.0;
  static const double _defaultIntroTabWidth = 56.0;
  static const double _defaultReplyTabWidth = 84.0;

  final HarmonyVideoAdapter? adapter;
  final TabController? tabController;
  final List<String>? tabs;
  final int? selectedIndex;
  final int? replyCount;
  final bool? danmakuEnabled;
  final bool showDanmakuControls;
  final bool? showIncognitoBadge;
  final bool showDragHandle;
  final bool needIndicator;
  final bool preferNestedAnimToTop;
  final Color? backgroundColor;
  final Color? accentColor;
  final ValueChanged<int>? onTabTap;
  final VoidCallback? onSendDanmaku;
  final VoidCallback? onToggleDanmaku;

  @override
  State<HarmonyVideoToolbar> createState() => _HarmonyVideoToolbarState();
}

class _HarmonyVideoToolbarState extends State<HarmonyVideoToolbar> {
  final List<GlobalKey> _tabKeys = <GlobalKey>[];
  List<double> _tabWidths = const <double>[];
  TabController? _boundController;
  int? _pressedTabIndex;
  bool _measureScheduled = false;

  TabController? get _effectiveTabController =>
      widget.tabController ?? widget.adapter?.tabController;

  List<String> _resolveTabs() {
    if (widget.tabs != null) {
      return widget.tabs!;
    }
    final adapter = widget.adapter;
    if (adapter != null) {
      return adapter.resolveTabLabels();
    }
    return const <String>['简介', '评论'];
  }

  @override
  void initState() {
    super.initState();
    _syncTabKeys(_resolveTabs().length);
    _attachTabController(_effectiveTabController);
  }

  @override
  void didUpdateWidget(covariant HarmonyVideoToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTabKeys(_resolveTabs().length);
    final nextController = _effectiveTabController;
    if (!identical(nextController, _boundController)) {
      _detachTabController();
      _attachTabController(nextController);
    }
  }

  @override
  void dispose() {
    _detachTabController();
    super.dispose();
  }

  void _attachTabController(TabController? controller) {
    _boundController = controller;
    _boundController?.animation?.addListener(_handleTabAnimation);
    _boundController?.addListener(_handleTabIndexChange);
  }

  void _detachTabController() {
    _boundController?.animation?.removeListener(_handleTabAnimation);
    _boundController?.removeListener(_handleTabIndexChange);
    _boundController = null;
  }

  void _handleTabAnimation() {
    if (mounted) {
      setState(() {});
    }
  }

  void _handleTabIndexChange() {
    if (mounted) {
      setState(() {});
    }
  }

  void _syncTabKeys(int count) {
    while (_tabKeys.length < count) {
      _tabKeys.add(GlobalKey());
    }
    if (_tabKeys.length > count) {
      _tabKeys.removeRange(count, _tabKeys.length);
    }
    if (_tabWidths.length != count) {
      _tabWidths = List<double>.generate(
        count,
        (int i) => i == 0
            ? HarmonyVideoToolbar._defaultIntroTabWidth
            : HarmonyVideoToolbar._defaultReplyTabWidth,
        growable: false,
      );
    }
    _scheduleMeasureTabs();
  }

  void _scheduleMeasureTabs() {
    if (_measureScheduled) {
      return;
    }
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      _measureTabs();
    });
  }

  void _measureTabs() {
    if (!mounted || _tabKeys.isEmpty) {
      return;
    }
    var changed = false;
    final measured = List<double>.from(_tabWidths);
    for (int i = 0; i < _tabKeys.length; i++) {
      final ctx = _tabKeys[i].currentContext;
      final renderObject = ctx?.findRenderObject();
      if (renderObject is RenderBox && renderObject.hasSize) {
        final w = renderObject.size.width;
        if (w.isFinite && w > 0.0 && (w - measured[i]).abs() > 0.5) {
          measured[i] = w;
          changed = true;
        }
      }
    }
    if (changed && mounted) {
      setState(() => _tabWidths = measured);
    }
  }

  double _currentVisualPosition(int tabCount) {
    if (tabCount <= 1) {
      return 0.0;
    }
    final tabCtr = _effectiveTabController;
    if (tabCtr != null) {
      final raw = tabCtr.animation?.value ?? tabCtr.index.toDouble();
      return raw.clamp(0.0, (tabCount - 1).toDouble());
    }
    final idx = widget.selectedIndex ?? 0;
    return idx.clamp(0, tabCount - 1).toDouble();
  }

  double _indicatorOffsetX(double visualPosition) {
    if (_tabWidths.isEmpty) {
      return 0.0;
    }
    final clamped = visualPosition.clamp(
      0.0,
      (_tabWidths.length - 1).toDouble(),
    );
    final lower = clamped.floor();
    final upper = clamped.ceil();
    final t = clamped - lower;

    double centerOf(int index) {
      var x = 0.0;
      for (int i = 0; i < index; i++) {
        x += _tabWidths[i];
      }
      return x + _tabWidths[index] / 2.0;
    }

    final center = lower == upper
        ? centerOf(lower)
        : centerOf(lower) + (centerOf(upper) - centerOf(lower)) * t;
    return math.max(0.0, center - HarmonyVideoToolbar._pillWidth / 2.0);
  }

  double _totalTabsWidth() {
    var total = 0.0;
    for (final w in _tabWidths) {
      total += w;
    }
    return total;
  }

  double _danmakuHintMinWidth(double textScale) {
    final scale = textScale.isFinite && textScale > 1.0 ? textScale : 1.0;
    // Matches VideoDetail.ets `danmakuHintMinWidth`: 12dp left padding,
    // 38dp toggle button, 5 CJK chars @ 12.5sp * scale, and 10dp buffer.
    return 12.0 + 38.0 + (5.0 * 12.5 * scale).ceilToDouble() + 10.0;
  }

  double _danmakuComposerWidth({
    required double toolbarWidth,
    required double viewportHeight,
    required double textScale,
    required bool danmakuOn,
    required bool showIncognito,
  }) {
    if (!danmakuOn) {
      return 40.0;
    }
    final isMedium =
        toolbarWidth >= 600.0 &&
        toolbarWidth < 840.0 &&
        viewportHeight >= 600.0 &&
        viewportHeight < 840.0;
    final isLargePortrait =
        toolbarWidth >= 600.0 &&
        toolbarWidth <= viewportHeight &&
        viewportHeight >= 840.0;
    final hintMin = _danmakuHintMinWidth(textScale);
    final maximum = math.max(
      isMedium || isLargePortrait ? 240.0 : 126.0,
      hintMin,
    );
    final tabsWidth = _totalTabsWidth();
    final available =
        toolbarWidth - 24.0 - tabsWidth - 8.0 - (showIncognito ? 44.0 : 0.0);
    return math.min(maximum, math.max(40.0, available));
  }

  void _handleTabTap(int index, String label) {
    if (widget.onTabTap != null) {
      widget.onTabTap!(index);
      return;
    }
    final adapter = widget.adapter;
    if (adapter != null) {
      adapter.selectTab(
        index,
        tabLabel: label,
        preferNestedAnimToTop: widget.preferNestedAnimToTop,
      );
      return;
    }
    final tabCtr = _effectiveTabController;
    if (tabCtr != null && index >= 0 && index < tabCtr.length) {
      tabCtr.animateTo(index);
    }
  }

  void _handleSendDanmaku() {
    if (widget.onSendDanmaku != null) {
      widget.onSendDanmaku!();
      return;
    }
    widget.adapter?.openSendDanmakuSheet();
  }

  void _handleToggleDanmaku() {
    if (widget.onToggleDanmaku != null) {
      widget.onToggleDanmaku!();
      return;
    }
    widget.adapter?.toggleDanmaku();
  }

  @override
  Widget build(BuildContext context) {
    final nextController = _effectiveTabController;
    if (!identical(nextController, _boundController)) {
      _detachTabController();
      _attachTabController(nextController);
    }
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = widget.accentColor ?? theme.colorScheme.primary;
    final reduced = HarmonyMotionTokens.isReduced(context);
    final tabs = _resolveTabs();
    if (_tabKeys.length != tabs.length) {
      _syncTabKeys(tabs.length);
    }
    final showIncognito =
        widget.showIncognitoBadge ?? widget.adapter?.isHistoryPaused ?? false;
    final bgColor =
        widget.backgroundColor ??
        (isDark ? const Color(0xFF121317) : const Color(0xFFFFFFFF));

    final toolbarRow = LayoutBuilder(
      builder: (BuildContext ctx, BoxConstraints constraints) {
        final toolbarWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(ctx).width;
        final viewportHeight = MediaQuery.sizeOf(ctx).height;
        final textScale = MediaQuery.textScalerOf(ctx).scale(1.0);

        return DecoratedBox(
          decoration: BoxDecoration(
            color: bgColor,
            border: Border(
              bottom: BorderSide(
                color: HarmonySurfaceTokens.divider(isDark),
                width: 0.5,
              ),
            ),
          ),
          child: SizedBox(
            height: HarmonyVideoToolbar.toolbarHeight,
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.only(left: 8.0, right: 16.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  if (tabs.isNotEmpty)
                    _buildTabBar(
                      tabs: tabs,
                      isDark: isDark,
                      accent: accent,
                      reduced: reduced,
                    ),
                  if (showIncognito) _buildIncognitoBadge(isDark),
                  const Spacer(),
                  if (widget.showDanmakuControls)
                    _buildDanmakuSlot(
                      toolbarWidth: toolbarWidth,
                      viewportHeight: viewportHeight,
                      textScale: textScale,
                      isDark: isDark,
                      accent: accent,
                      reduced: reduced,
                      showIncognito: showIncognito,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (!widget.showDragHandle) {
      return toolbarRow;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ColoredBox(
          color: bgColor,
          child: SizedBox(
            width: double.infinity,
            height: HarmonyVideoToolbar.dragHandleHeight,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF353841)
                      : const Color(0xFFD8DCE4),
                  borderRadius: const BorderRadius.all(
                    Radius.circular(HarmonySurfaceTokens.radiusPill),
                  ),
                ),
                child: const SizedBox(width: 34.0, height: 4.0),
              ),
            ),
          ),
        ),
        toolbarRow,
      ],
    );
  }

  Widget _buildTabBar({
    required List<String> tabs,
    required bool isDark,
    required Color accent,
    required bool reduced,
  }) {
    final visualPos = _currentVisualPosition(tabs.length);
    final activeRounded = visualPos.round();
    final showPill = widget.needIndicator && tabs.length > 1;
    final indicatorX = _indicatorOffsetX(visualPos);

    final indicatorPill = IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: accent,
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusPill),
          ),
        ),
        child: const SizedBox(
          width: HarmonyVideoToolbar._pillWidth,
          height: HarmonyVideoToolbar._pillHeight,
        ),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.bottomLeft,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (int i = 0; i < tabs.length; i++)
              _buildTabItem(
                index: i,
                label: tabs[i],
                active: activeRounded == i,
                isDark: isDark,
                accent: accent,
                reduced: reduced,
              ),
          ],
        ),
        if (showPill)
          if (_effectiveTabController != null)
            Positioned(left: indicatorX, bottom: 2.0, child: indicatorPill)
          else
            AnimatedPositioned(
              left: indicatorX,
              bottom: 2.0,
              duration: HarmonyTabMotion.duration(reduced: reduced),
              curve: HarmonyTabMotion.curve(reduced: reduced),
              child: indicatorPill,
            ),
      ],
    );
  }

  Widget _buildTabItem({
    required int index,
    required String label,
    required bool active,
    required bool isDark,
    required Color accent,
    required bool reduced,
  }) {
    final activeTextColor = isDark
        ? const Color(0xFFF1F3F6)
        : const Color(0xFF14171C);
    final inactiveTextColor = isDark
        ? const Color(0xFF8C929D)
        : const Color(0xFF6E7580);
    final duration = HarmonyMotionTokens.duration(
      const Duration(milliseconds: 140),
      reduced: reduced,
    );
    final isPressed = _pressedTabIndex == index;
    final isReplyTab = label == '评论';

    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: GestureDetector(
        key: _tabKeys[index],
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressedTabIndex = index),
        onTapUp: (_) => setState(() => _pressedTabIndex = null),
        onTapCancel: () => setState(() => _pressedTabIndex = null),
        onTap: () => _handleTabTap(index, label),
        child: AnimatedOpacity(
          opacity: isPressed ? 0.62 : 1.0,
          duration: HarmonyMotionTokens.duration(
            HarmonyMotionTokens.feedback,
            reduced: reduced,
          ),
          curve: HarmonyMotionTokens.pressCurve(reduced: reduced),
          child: SizedBox(
            height: HarmonyVideoToolbar.toolbarHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14.0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  AnimatedDefaultTextStyle(
                    duration: duration,
                    curve: Curves.easeOut,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                      color: active ? activeTextColor : inactiveTextColor,
                      height: 1.2,
                    ),
                    child: Text(label, maxLines: 1, softWrap: false),
                  ),
                  if (isReplyTab)
                    _buildReplyCountBadge(
                      active: active,
                      isDark: isDark,
                      accent: accent,
                      duration: duration,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReplyCountBadge({
    required bool active,
    required bool isDark,
    required Color accent,
    required Duration duration,
  }) {
    final replyCountRx = widget.replyCount == null
        ? widget.adapter?.replyCountRx
        : null;

    Widget buildChip(int count) {
      if (count < 0) {
        return const SizedBox.shrink();
      }
      final formatted = NumUtils.numFormat(count);
      _scheduleMeasureTabs();
      return Padding(
        padding: const EdgeInsets.only(left: 5.0),
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 1.5),
          decoration: BoxDecoration(
            color: active
                ? HarmonySurfaceTokens.accentTint(accent, isDark)
                : HarmonySurfaceTokens.insetBg(isDark),
            borderRadius: const BorderRadius.all(
              Radius.circular(HarmonySurfaceTokens.radiusPill),
            ),
          ),
          child: Text(
            formatted,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: 11.0,
              fontWeight: FontWeight.w500,
              height: 1.15,
              color: active
                  ? accent
                  : (isDark
                        ? const Color(0xFF8C929D)
                        : const Color(0xFF6E7580)),
              fontFeatures: HarmonyTypographyTokens.tabularFigures,
            ),
          ),
        ),
      );
    }

    if (replyCountRx != null) {
      return Obx(() => buildChip(replyCountRx.value));
    }
    return buildChip(widget.replyCount ?? widget.adapter?.replyCount ?? -1);
  }

  Widget _buildIncognitoBadge(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4.0),
      child: Semantics(
        label: '无痕播放模式',
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: HarmonySurfaceTokens.insetBg(isDark),
            borderRadius: const BorderRadius.all(
              Radius.circular(HarmonySurfaceTokens.radiusPill),
            ),
            border: Border.all(
              width: 0.6,
              color: isDark ? const Color(0x1FFFFFFF) : const Color(0x140F172A),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7.0, vertical: 2.0),
            child: Text(
              '无痕',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                color: isDark
                    ? const Color(0xFFD5DCE6)
                    : const Color(0xFF525866),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDanmakuSlot({
    required double toolbarWidth,
    required double viewportHeight,
    required double textScale,
    required bool isDark,
    required Color accent,
    required bool reduced,
    required bool showIncognito,
  }) {
    final danmakuRx = widget.danmakuEnabled == null
        ? widget.adapter?.enableShowDanmakuRx
        : null;

    Widget buildCapsule(bool danmakuOn) {
      final width = _danmakuComposerWidth(
        toolbarWidth: toolbarWidth,
        viewportHeight: viewportHeight,
        textScale: textScale,
        danmakuOn: danmakuOn,
        showIncognito: showIncognito,
      );
      final showHint = danmakuOn && width >= _danmakuHintMinWidth(textScale);
      final animDuration = HarmonyMotionTokens.duration(
        const Duration(milliseconds: 220),
        reduced: reduced,
      );

      return AnimatedContainer(
        duration: animDuration,
        curve: Curves.easeInOut,
        width: width,
        height: 32.0,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: HarmonySurfaceTokens.insetBg(isDark),
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusPill),
          ),
          border: Border.all(
            width: 0.6,
            color: HarmonySurfaceTokens.cardBorder(isDark),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (danmakuOn) ...<Widget>[
              Expanded(
                child: HarmonyPressable(
                  onTap: _handleSendDanmaku,
                  pressedScale: 0.97,
                  pressedOpacity: 0.72,
                  semanticLabel: '点我发弹幕',
                  child: SizedBox(
                    height: 32.0,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 12.0, right: 4.0),
                        child: Text(
                          showHint ? '点我发弹幕' : '',
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w400,
                            color: isDark
                                ? const Color(0xFF757A81)
                                : const Color(0xFF9499A0),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              ColoredBox(
                color: isDark
                    ? const Color(0xFF383B40)
                    : const Color(0xFFDCE0E4),
                child: const SizedBox(width: 0.5, height: 14.0),
              ),
            ],
            HarmonyPressable(
              onTap: _handleToggleDanmaku,
              pressedScale: 0.88,
              pressedOpacity: 0.72,
              semanticLabel: danmakuOn ? '关闭弹幕' : '开启弹幕',
              child: SizedBox(
                width: danmakuOn ? 38.0 : 38.8,
                height: 32.0,
                child: Center(
                  child: Icon(
                    danmakuOn ? CustomIcons.dm_on : CustomIcons.dm_off,
                    size: 20.0,
                    color: danmakuOn
                        ? accent
                        : HarmonyTypographyTokens.metadata(isDark),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (danmakuRx != null) {
      return Obx(() => buildCapsule(danmakuRx.value));
    }
    return buildCapsule(
      widget.danmakuEnabled ?? widget.adapter?.isDanmakuEnabled ?? true,
    );
  }
}
