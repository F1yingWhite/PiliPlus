import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/harmony/adapters/harmony_dynamics_adapter.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/models/common/image_type.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Placement orientation for [HarmonyDynamicUpSidebar].
enum HarmonyUpSidebarEdge { left, right, top }

/// Faithful Flutter/HarmonyOS 7 port of `DynamicUpSidebar.ets` (`5a045bc`),
/// backed by PiliPlus's real `DynamicsController.loadingState` & `onSelectUp`
/// through [HarmonyDynamicsAdapter].
///
/// Features:
/// - Collapsible `Live(N)` live section with `135°` `#FF5C8A -> #F53F3F -> #FF7A45`
///   live gradient ring and `'Live'` badge; tap opens live room, long-press
///   opens user space.
/// - Pinned `"全部动态"` green badge entry and `"我"` self-avatar entry.
/// - Followed UP avatar rail with unread red dot (`hasUpdate`), active accent
///   vertical indicator pill (`3×22`) & `2px` accent avatar ring, dimmed
///   non-selected avatars (`0.52`), tactile press scale (`0.94`), tap-to-toggle
///   UP filtering, and scroll-end pagination.
class HarmonyDynamicUpSidebar extends StatefulWidget {
  const HarmonyDynamicUpSidebar({
    super.key,
    required this.adapter,
    this.edge,
    this.topInset = 0.0,
    this.bottomInset = 96.0,
    this.onSelectionChanged,
  });

  final HarmonyDynamicsAdapter adapter;
  final HarmonyUpSidebarEdge? edge;
  final double topInset;
  final double bottomInset;
  final VoidCallback? onSelectionChanged;

  static const double railWidth = 66.0;
  static const double topStripHeight = 82.0;

  @override
  State<HarmonyDynamicUpSidebar> createState() =>
      _HarmonyDynamicUpSidebarState();
}

class _HarmonyDynamicUpSidebarState extends State<HarmonyDynamicUpSidebar> {
  HarmonyUpSidebarEdge get _resolvedEdge {
    if (widget.edge != null) {
      return widget.edge!;
    }
    return switch (widget.adapter.upPanelPosition) {
      UpPanelPosition.top => HarmonyUpSidebarEdge.top,
      UpPanelPosition.rightFixed ||
      UpPanelPosition.rightDrawer => HarmonyUpSidebarEdge.right,
      UpPanelPosition.leftFixed ||
      UpPanelPosition.leftDrawer => HarmonyUpSidebarEdge.left,
    };
  }

  void _handleTabChange() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    widget.adapter.tabController.addListener(_handleTabChange);
  }

  @override
  void didUpdateWidget(covariant HarmonyDynamicUpSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.adapter.tabController != widget.adapter.tabController) {
      oldWidget.adapter.tabController.removeListener(_handleTabChange);
      widget.adapter.tabController.addListener(_handleTabChange);
    }
  }

  @override
  void dispose() {
    widget.adapter.tabController.removeListener(_handleTabChange);
    super.dispose();
  }

  void _onSelectUp(UpItem item) {
    widget.adapter.toggleOrSelectUp(item);
    setState(() {});
    widget.onSelectionChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final edge = _resolvedEdge;
    final isTop = edge == HarmonyUpSidebarEdge.top;

    final railBg = isDark ? const Color(0xFF0B0C10) : const Color(0xFFECEFF4);
    final borderColor = HarmonySurfaceTokens.cardBorder(isDark);
    final border = switch (edge) {
      HarmonyUpSidebarEdge.left => Border(
        right: BorderSide(color: borderColor, width: 0.5),
      ),
      HarmonyUpSidebarEdge.right => Border(
        left: BorderSide(color: borderColor, width: 0.5),
      ),
      HarmonyUpSidebarEdge.top => Border(
        bottom: BorderSide(color: borderColor, width: 0.5),
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(color: railBg, border: border),
      child: SizedBox(
        width: isTop ? double.infinity : HarmonyDynamicUpSidebar.railWidth,
        height: isTop
            ? HarmonyDynamicUpSidebar.topStripHeight
            : double.infinity,
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (ScrollEndNotification notification) {
            final metrics = notification.metrics;
            if (metrics.pixels >= metrics.maxScrollExtent - 300.0) {
              widget.adapter.onLoadMoreUpList();
            }
            return false;
          },
          child: Obx(
            () => _buildStateContent(
              context: context,
              state: widget.adapter.upLoadingState.value,
              isDark: isDark,
              accent: accent,
              railBg: railBg,
              edge: edge,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStateContent({
    required BuildContext context,
    required LoadingState<FollowUpModel> state,
    required bool isDark,
    required Color accent,
    required Color railBg,
    required HarmonyUpSidebarEdge edge,
  }) {
    return switch (state) {
      Loading() => _buildLoadingPlaceholder(isDark: isDark, edge: edge),
      Success(:final response) => _buildRailScrollView(
        context: context,
        upData: response,
        isDark: isDark,
        accent: accent,
        railBg: railBg,
        edge: edge,
      ),
      Error() => Center(
        child: HarmonyPressable(
          onTap: widget.adapter.onReloadUpList,
          pressedScale: HarmonyMotionTokens.pressScaleIcon,
          semanticLabel: '重新加载关注列表',
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: HarmonySurfaceTokens.accentTint(accent, isDark),
              border: Border.all(
                color: HarmonySurfaceTokens.accentBorder(accent, isDark),
                width: 0.75,
              ),
            ),
            child: SizedBox(
              width: 36.0,
              height: 36.0,
              child: Icon(Icons.refresh_rounded, size: 18.0, color: accent),
            ),
          ),
        ),
      ),
    };
  }

  Widget _buildLoadingPlaceholder({
    required bool isDark,
    required HarmonyUpSidebarEdge edge,
  }) {
    final isTop = edge == HarmonyUpSidebarEdge.top;
    final fill = HarmonySurfaceTokens.skeletonBase(isDark);
    if (isTop) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14.0),
        child: Row(
          children: List<Widget>.generate(
            5,
            (_) => Padding(
              padding: const EdgeInsets.only(right: 16.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: fill,
                    ),
                    child: const SizedBox(width: 38.0, height: 38.0),
                  ),
                  const SizedBox(height: 6.0),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(4.0),
                      ),
                    ),
                    child: const SizedBox(width: 32.0, height: 8.0),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(top: widget.topInset + 16.0),
      child: Column(
        children: List<Widget>.generate(
          6,
          (_) => Padding(
            padding: const EdgeInsets.only(bottom: 16.0),
            child: Column(
              children: <Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: fill,
                  ),
                  child: const SizedBox(width: 38.0, height: 38.0),
                ),
                const SizedBox(height: 5.0),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: const BorderRadius.all(Radius.circular(4.0)),
                  ),
                  child: const SizedBox(width: 36.0, height: 8.0),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRailScrollView({
    required BuildContext context,
    required FollowUpModel upData,
    required bool isDark,
    required Color accent,
    required Color railBg,
    required HarmonyUpSidebarEdge edge,
  }) {
    final isTop = edge == HarmonyUpSidebarEdge.top;
    final liveList = upData.liveUsers?.items ?? const <LiveUserItem>[];
    final liveCount = upData.liveUsers?.count ?? liveList.length;
    final upList = upData.upList ?? const <UpItem>[];
    final showLive = widget.adapter.showLiveUp;
    final myMid = widget.adapter.myMid;
    final selectedMid = widget.adapter.currentMid;

    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: CustomScrollView(
        scrollDirection: isTop ? Axis.horizontal : Axis.vertical,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        controller: widget.adapter.upScrollController,
        slivers: <Widget>[
          if (!isTop && widget.topInset > 0.0)
            SliverToBoxAdapter(child: SizedBox(height: widget.topInset)),
          if (isTop) const SliverToBoxAdapter(child: SizedBox(width: 8.0)),
          // Collapsible Live(N) header
          SliverToBoxAdapter(
            child: _buildLiveHeader(
              liveCount: liveCount,
              expanded: showLive,
              isDark: isDark,
              accent: accent,
              isTop: isTop,
            ),
          ),
          // Live UP avatars
          if (showLive && liveList.isNotEmpty)
            SliverList.builder(
              itemCount: liveList.length,
              itemBuilder: (BuildContext ctx, int index) {
                final liveItem = liveList[index];
                return _buildAvatarCell(
                  context: ctx,
                  item: liveItem,
                  isAll: false,
                  isLiveItem: true,
                  selectedMid: selectedMid,
                  isDark: isDark,
                  accent: accent,
                  railBg: railBg,
                  edge: edge,
                );
              },
            ),
          // Pinned "全部动态"
          SliverToBoxAdapter(
            child: _buildAvatarCell(
              context: context,
              item: UpItem(face: '', uname: '全部动态', mid: -1),
              isAll: true,
              isLiveItem: false,
              selectedMid: selectedMid,
              isDark: isDark,
              accent: accent,
              railBg: railBg,
              edge: edge,
            ),
          ),
          // Pinned "我"
          if (myMid > 0)
            SliverToBoxAdapter(
              child: Obx(
                () => _buildAvatarCell(
                  context: context,
                  item: UpItem(
                    uname: '我',
                    face: widget.adapter.accountFace.value,
                    mid: myMid,
                  ),
                  isAll: false,
                  isLiveItem: false,
                  selectedMid: selectedMid,
                  isDark: isDark,
                  accent: accent,
                  railBg: railBg,
                  edge: edge,
                ),
              ),
            ),
          // Followed UPs
          if (upList.isNotEmpty)
            SliverList.builder(
              itemCount: upList.length,
              itemBuilder: (BuildContext ctx, int index) {
                return _buildAvatarCell(
                  context: ctx,
                  item: upList[index],
                  isAll: false,
                  isLiveItem: false,
                  selectedMid: selectedMid,
                  isDark: isDark,
                  accent: accent,
                  railBg: railBg,
                  edge: edge,
                );
              },
            ),
          SliverToBoxAdapter(
            child: isTop
                ? const SizedBox(width: 14.0)
                : SizedBox(height: widget.bottomInset),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveHeader({
    required int liveCount,
    required bool expanded,
    required bool isDark,
    required Color accent,
    required bool isTop,
  }) {
    final hasLive = liveCount > 0;
    final textColor = hasLive
        ? accent
        : (isDark ? const Color(0xFF8E96A4) : const Color(0xFF64748B));

    final child = isTop
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'Live($liveCount)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                    fontFeatures: HarmonyTypographyTokens.tabularFigures,
                  ),
                ),
                const SizedBox(width: 2.0),
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_right_rounded
                      : Icons.keyboard_arrow_left_rounded,
                  size: 14.0,
                  color: textColor,
                ),
              ],
            ),
          )
        : SizedBox(
            width: double.infinity,
            height: 44.0,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  'Live($liveCount)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                    fontFeatures: HarmonyTypographyTokens.tabularFigures,
                  ),
                ),
                const SizedBox(height: 1.0),
                Text(
                  expanded ? '▲' : '▼',
                  style: TextStyle(fontSize: 8.5, color: textColor),
                ),
              ],
            ),
          );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTap: PlatformUtils.isMobile
          ? null
          : widget.adapter.openLiveFollowList,
      child: HarmonyPressable(
        onTap: () {
          widget.adapter.toggleLiveSection();
          setState(() {});
        },
        onLongPress: widget.adapter.openLiveFollowList,
        pressedScale: HarmonyMotionTokens.pressScaleButton,
        pressedOpacity: HarmonyMotionTokens.pressOpacity,
        semanticLabel: '正在直播 $liveCount 位，点击展开或收起',
        child: child,
      ),
    );
  }

  Widget _buildAvatarCell({
    required BuildContext context,
    required UpItem item,
    required bool isAll,
    required bool isLiveItem,
    required int selectedMid,
    required bool isDark,
    required Color accent,
    required Color railBg,
    required HarmonyUpSidebarEdge edge,
  }) {
    final isTop = edge == HarmonyUpSidebarEdge.top;
    final isSelected = !isLiveItem && selectedMid == item.mid;
    final isDimmed = !isLiveItem && selectedMid != -1 && !isSelected;
    final hasUnread = !isAll && !isLiveItem && (item.hasUpdate ?? false);
    final label = item.uname ?? '';
    final labelColor = isSelected
        ? accent
        : (isDark ? const Color(0xFFB8BFC9) : const Color(0xFF525A68));

    Widget avatarCore;
    if (isAll) {
      avatarCore = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF5CB67B),
          border: Border.all(
            color: selectedMid == -1
                ? accent
                : HarmonySurfaceTokens.cardBorder(isDark),
            width: selectedMid == -1 ? 2.0 : 0.6,
          ),
        ),
        child: SizedBox(
          width: 38.0,
          height: 38.0,
          child: Center(
            child: Image.asset(
              Assets.logo2,
              width: 24.0,
              height: 24.0,
              cacheWidth: 24.cacheSize(context),
              color: const Color(0xFFFFFFFF),
            ),
          ),
        ),
      );
    } else if (isLiveItem) {
      avatarCore = DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Color(0xFFFF5C8A),
              Color(0xFFF53F3F),
              Color(0xFFFF7A45),
            ],
            stops: <double>[0.0, 0.55, 1.0],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(2.0),
          child: DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle, color: railBg),
            child: Padding(
              padding: const EdgeInsets.all(1.0),
              child: NetworkImgLayer(
                width: 34.0,
                height: 34.0,
                src: item.face,
                type: ImageType.avatar,
              ),
            ),
          ),
        ),
      );
    } else {
      avatarCore = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected
                ? accent
                : HarmonySurfaceTokens.cardBorder(isDark),
            width: isSelected ? 2.0 : 0.6,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all(isSelected ? 1.5 : 0.6),
          child: NetworkImgLayer(
            width: isSelected ? 35.0 : 37.0,
            height: isSelected ? 35.0 : 37.0,
            src: item.face,
            type: ImageType.avatar,
          ),
        ),
      );
    }

    final avatarWithBadges = SizedBox(
      width: 42.0,
      height: 42.0,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: <Widget>[
          avatarCore,
          if (isLiveItem)
            Positioned(
              bottom: -2.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFF53F3F),
                  borderRadius: const BorderRadius.all(Radius.circular(6.0)),
                  border: Border.all(color: railBg, width: 1.0),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4.5, vertical: 0.5),
                  child: Text(
                    'Live',
                    style: TextStyle(
                      fontSize: 8.0,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFFFFFF),
                      height: 1.15,
                    ),
                  ),
                ),
              ),
            ),
          if (hasUnread)
            Positioned(
              top: 1.0,
              right: 1.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: HarmonyColorUtil.danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: railBg, width: 1.5),
                ),
                child: const SizedBox(width: 9.0, height: 9.0),
              ),
            ),
        ],
      ),
    );

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        avatarWithBadges,
        const SizedBox(height: 4.0),
        SizedBox(
          width: isTop ? 60.0 : 56.0,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: (isSelected || isLiveItem)
                  ? FontWeight.w600
                  : FontWeight.w400,
              color: labelColor,
              height: 1.2,
            ),
          ),
        ),
      ],
    );

    Widget cell;
    if (isTop) {
      cell = SizedBox(
        width: 68.0,
        height: HarmonyDynamicUpSidebar.topStripHeight,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            column,
            if (isSelected)
              Positioned(
                bottom: 3.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: const BorderRadius.all(Radius.circular(1.5)),
                  ),
                  child: const SizedBox(width: 18.0, height: 3.0),
                ),
              ),
          ],
        ),
      );
    } else {
      cell = Padding(
        padding: const EdgeInsets.symmetric(vertical: 6.0),
        child: SizedBox(
          width: double.infinity,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              if (isSelected)
                Positioned(
                  left: edge == HarmonyUpSidebarEdge.left ? 1.5 : null,
                  right: edge == HarmonyUpSidebarEdge.right ? 1.5 : null,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(1.5),
                      ),
                    ),
                    child: const SizedBox(width: 3.0, height: 22.0),
                  ),
                ),
              column,
            ],
          ),
        ),
      );
    }

    final reduced = HarmonyMotionTokens.isReduced(context);
    cell = AnimatedOpacity(
      opacity: isDimmed ? 0.52 : 1.0,
      duration: HarmonyMotionTokens.duration(
        HarmonyMotionTokens.feedback,
        reduced: reduced,
      ),
      child: cell,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTap: (!isAll && !PlatformUtils.isMobile)
          ? () => widget.adapter.openUserSpace(item.mid)
          : null,
      child: HarmonyPressable(
        onTap: () {
          if (isLiveItem && item is LiveUserItem) {
            widget.adapter.openLiveRoom(item.roomId);
          } else {
            _onSelectUp(item);
          }
        },
        onLongPress: isAll
            ? null
            : () => widget.adapter.openUserSpace(item.mid),
        pressedScale: HarmonyMotionTokens.pressScaleButton,
        pressedOpacity: HarmonyMotionTokens.pressOpacitySurface,
        semanticLabel: isLiveItem ? '$label 直播中' : label,
        child: cell,
      ),
    );
  }
}
