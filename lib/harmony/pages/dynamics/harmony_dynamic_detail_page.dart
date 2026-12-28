import 'dart:ui' show ImageFilter;

import 'package:PiliPlus/common/widgets/button/style.dart';
import 'package:PiliPlus/common/widgets/flutter/dyn_tab_bar.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show ReloadScrollPhysics, platformAlwaysClampingPhysics;
import 'package:PiliPlus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_to_box_adapter.dart';
import 'package:PiliPlus/common/widgets/tap_region_surface.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/harmony/adapters/harmony_dynamics_adapter.dart';
import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/harmony/widgets/harmony_liquid_glass_header.dart';
import 'package:PiliPlus/models/common/image_type.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/common/dyn/common_dyn_page.dart';
import 'package:PiliPlus/pages/common/dyn/dyn_layout.dart';
import 'package:PiliPlus/pages/common/dyn/like_list/view.dart';
import 'package:PiliPlus/pages/common/dyn/repost_list/view.dart';
import 'package:PiliPlus/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:PiliPlus/pages/dynamics_detail/controller.dart';
import 'package:PiliPlus/utils/extension/context_ext.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Native liquid-glass floating header for Dynamic Detail ported faithfully
/// from `ImmersiveDynamicHeader.ets` (`5a045bc`).
///
/// Renders:
/// - Compact top protective mist + subtle progressive blur confined strictly
///   to the header band (`topInset + 52`) so author metadata & first lines stay
///   crisp and unobstructed.
/// - Circular `38×38` frosted back glass capsule (`44×44` hit target).
/// - Animated frosted author capsule (`26×26` avatar + author name) that fades
///   and scales in once the author row scrolls past the header.
/// - Optional landscape ratio toggle & `38×38` frosted more-actions capsule.
class HarmonyImmersiveDynamicHeader extends StatelessWidget {
  const HarmonyImmersiveDynamicHeader({
    super.key,
    required this.face,
    required this.uname,
    required this.showAuthor,
    required this.onBack,
    this.title = '',
    this.showMore = true,
    this.onAuthorTap,
    this.onMore,
    this.extraAction,
    this.includeStatusBar = true,
    this.nativeHeaderHeight = 48.0,
    this.glassEnabled,
  });

  final String face;
  final String uname;
  final bool showAuthor;
  final VoidCallback onBack;
  final String title;
  final bool showMore;
  final VoidCallback? onAuthorTap;
  final VoidCallback? onMore;
  final Widget? extraAction;
  final bool includeStatusBar;
  final double nativeHeaderHeight;
  final bool? glassEnabled;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassOn = glassEnabled ?? HarmonyPlatform.glassEnabled.value;
    final topInset = includeStatusBar ? MediaQuery.paddingOf(context).top : 0.0;
    final textColor = isDark
        ? const Color(0xFFF1F3F6)
        : const Color(0xFF0F172A);
    final totalHeight = topInset + nativeHeaderHeight + 4.0;
    final reduced = HarmonyMotionTokens.isReduced(context);

    final mistColors = glassOn
        ? (isDark
              ? const <Color>[
                  Color(0xA616171B),
                  Color(0x5416171B),
                  Color(0x1416171B),
                  Color(0x0016171B),
                ]
              : const <Color>[
                  Color(0xA6FFFFFF),
                  Color(0x54FFFFFF),
                  Color(0x14FFFFFF),
                  Color(0x00FFFFFF),
                ])
        : (isDark
              ? const <Color>[
                  Color(0xF216171B),
                  Color(0xCC16171B),
                  Color(0x0016171B),
                ]
              : const <Color>[
                  Color(0xF2FFFFFF),
                  Color(0xCCFFFFFF),
                  Color(0x00FFFFFF),
                ]);
    final mistStops = glassOn
        ? const <double>[0.0, 0.48, 0.80, 1.0]
        : const <double>[0.0, 0.62, 1.0];

    final shouldShowAuthor = uname.isNotEmpty && showAuthor;

    return SizedBox(
      width: double.infinity,
      height: totalHeight,
      child: Stack(
        alignment: Alignment.topLeft,
        children: <Widget>[
          // Subtle progressive top blur confined strictly to header band
          if (glassOn)
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRect(
                  child: ShaderMask(
                    shaderCallback: (Rect bounds) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Color(0xFFFFFFFF),
                        Color(0x99FFFFFF),
                        Color(0x28FFFFFF),
                        Color(0x00FFFFFF),
                      ],
                      stops: <double>[0.0, 0.48, 0.82, 1.0],
                    ).createShader(bounds),
                    blendMode: BlendMode.dstIn,
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 14.0, sigmaY: 14.0),
                      child: const ColoredBox(color: Colors.transparent),
                    ),
                  ),
                ),
              ),
            ),

          // Compact status-bar & header protective mist
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: mistColors,
                    stops: mistStops,
                  ),
                ),
              ),
            ),
          ),

          // Interactive header row
          Positioned(
            top: topInset,
            left: 16.0,
            right: 16.0,
            height: nativeHeaderHeight,
            child: Row(
              children: <Widget>[
                _HeaderGlassCircle(
                  icon: Icons.arrow_back_ios_new_rounded,
                  iconSize: 17.5,
                  iconColor: textColor,
                  glassOn: glassOn,
                  semanticLabel: '返回',
                  onTap: onBack,
                ),
                const SizedBox(width: 10.0),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AnimatedSwitcher(
                      duration: HarmonyMotionTokens.duration(
                        HarmonyMotionTokens.appearScaleIn,
                        reduced: reduced,
                      ),
                      reverseDuration: HarmonyMotionTokens.duration(
                        HarmonyMotionTokens.appearScaleOut,
                        reduced: reduced,
                      ),
                      switchInCurve: HarmonyMotionTokens.pressCurve(
                        reduced: reduced,
                      ),
                      switchOutCurve: HarmonyMotionTokens.sharpCurve,
                      transitionBuilder:
                          (Widget child, Animation<double> anim) {
                            if (reduced) {
                              return FadeTransition(
                                opacity: anim,
                                child: child,
                              );
                            }
                            return FadeTransition(
                              opacity: anim,
                              child: ScaleTransition(
                                scale: Tween<double>(
                                  begin: 0.92,
                                  end: 1.0,
                                ).animate(anim),
                                alignment: Alignment.centerLeft,
                                child: child,
                              ),
                            );
                          },
                      child: shouldShowAuthor
                          ? _AuthorGlassPill(
                              key: ValueKey<String>('author-$uname'),
                              face: face,
                              uname: uname,
                              isDark: isDark,
                              textColor: textColor,
                              glassOn: glassOn,
                              onTap: onAuthorTap,
                            )
                          : (title.isNotEmpty
                                ? IgnorePointer(
                                    key: ValueKey<String>('title-$title'),
                                    child: Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15.0,
                                        fontWeight: FontWeight.w500,
                                        color: textColor,
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey<String>('empty'),
                                  )),
                    ),
                  ),
                ),
                if (extraAction != null) ...<Widget>[
                  const SizedBox(width: 8.0),
                  extraAction!,
                ],
                if (showMore && onMore != null) ...<Widget>[
                  const SizedBox(width: 8.0),
                  _HeaderGlassCircle(
                    icon: Icons.more_horiz_rounded,
                    iconSize: 20.0,
                    iconColor: textColor,
                    glassOn: glassOn,
                    semanticLabel: '更多操作',
                    onTap: onMore!,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderGlassCircle extends StatelessWidget {
  const _HeaderGlassCircle({
    required this.icon,
    required this.iconSize,
    required this.iconColor,
    required this.glassOn,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final double iconSize;
  final Color iconColor;
  final bool glassOn;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HarmonyPressable(
      onTap: onTap,
      pressedScale: 0.92,
      pressedOpacity: 0.84,
      semanticLabel: semanticLabel,
      child: SizedBox(
        width: 44.0,
        height: 44.0,
        child: Center(
          child: HarmonyGlassCapsule(
            height: 38.0,
            width: 38.0,
            clearSurface: true,
            glassEnabled: glassOn,
            child: Center(
              child: Icon(icon, size: iconSize, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthorGlassPill extends StatelessWidget {
  const _AuthorGlassPill({
    super.key,
    required this.face,
    required this.uname,
    required this.isDark,
    required this.textColor,
    required this.glassOn,
    this.onTap,
  });

  final String face;
  final String uname;
  final bool isDark;
  final Color textColor;
  final bool glassOn;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return HarmonyPressable(
      onTap: onTap,
      pressedScale: 0.96,
      pressedOpacity: 0.84,
      semanticLabel: '查看 $uname 的个人空间',
      child: HarmonyGlassCapsule(
        height: 36.0,
        clearSurface: true,
        glassEnabled: glassOn,
        padding: const EdgeInsets.only(left: 5.0, right: 13.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: HarmonySurfaceTokens.cardBorder(isDark),
                  width: 0.5,
                ),
              ),
              child: NetworkImgLayer(
                width: 26.0,
                height: 26.0,
                src: face,
                type: ImageType.avatar,
              ),
            ),
            const SizedBox(width: 7.0),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180.0),
              child: Text(
                uname,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// HarmonyOS 7 Dynamic Detail page override for route `'/dynamicDetail'`.
///
/// Faithfully ports the `5a045bc` redesigned `DynamicDetail.ets` +
/// `ImmersiveDynamicHeader.ets` surface hierarchy (native liquid glass floating
/// header, compact progressive top blur, unobstructed `topInset + 54` dynamic
/// card spacing, separated editorial `cardBg` dynamic & comments containers,
/// segmented `最热 / 最新` sort pill) while reusing 100% of upstream PiliPlus's
/// `DynamicDetailController`, `DynamicPanel`, `DynRepostPage`, `DynLikePage`,
/// `CommonDynPageMultiState`, `DynReplyLocateStateMixin`, and reply/edit/repost
/// workflows.
class HarmonyDynamicDetailPage extends StatefulWidget {
  const HarmonyDynamicDetailPage({super.key});

  @override
  State<HarmonyDynamicDetailPage> createState() =>
      _HarmonyDynamicDetailPageState();
}

class _HarmonyDynamicDetailPageState
    extends CommonDynPageMultiState<HarmonyDynamicDetailPage>
    with DynReplyLocateStateMixin {
  late final TabController _tabController;
  late final HarmonyDynamicDetailAdapter _adapter;
  late final RxBool _isRefreshing = false.obs;
  ScrollableState? _scrollable;

  @override
  DynamicDetailController get controller => _adapter.controller;

  @override
  dynamic get arguments => _adapter.routeArguments;

  void _stopRefresh() {
    if (!mounted) return;
    _isRefreshing.value = false;
  }

  void _onRefresh(Future<void> future) {
    _isRefreshing.value = true;
    future.whenComplete(_stopRefresh);
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: DynType.values.length,
      initialIndex: DynType.reply.index,
      vsync: this,
    );
    _adapter = HarmonyDynamicDetailAdapter.fromRoute();
    if (_adapter.shouldJumpToCommentOnInit) {
      WidgetsBinding.instance.addPostFrameCallback(_jumpToComment);
    }
  }

  @override
  void dispose() {
    _scrollable = null;
    _tabController.dispose();
    super.dispose();
  }

  void _onEdit() {
    _adapter.openEditDynamic(
      context,
      isMounted: () => mounted,
      onItemUpdated: () => setState(() {}),
    );
  }

  void _jumpToComment([Object? _]) {
    if (!isPortrait) return;
    try {
      final position = PrimaryScrollController.of(context).position;
      position.jumpTo(position.maxScrollExtent);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = theme.brightness == Brightness.dark;
    final pageBg = HarmonySurfaceTokens.pageBg(isDark);

    return SelectionTapRegionSurface(
      isScrolling: () => _scrollable?.shouldIgnorePointer ?? false,
      child: SimpleScaffold(
        backgroundColor: pageBg,
        extendBodyBehindAppBar: true,
        appBar: _buildFloatingHeader(),
        body: ViewSafeArea.horizontal(
          child: fabAnimWrapper(
            child: isPortrait
                ? _buildPortrait(isDark)
                : _buildHorizontal(isDark),
          ),
        ),
        fab: SlideTransition(
          position: fabAnimation,
          child: _buildBottom(isDark),
        ),
      ),
    );
  }

  Widget _buildFloatingHeader() {
    return Obx(
      () => HarmonyImmersiveDynamicHeader(
        face: _adapter.authorFace,
        uname: _adapter.authorName,
        showAuthor: _adapter.showTitle.value,
        onBack: () => Navigator.maybeOf(context)?.maybePop(),
        onAuthorTap: _adapter.canOpenAuthorSpace
            ? _adapter.openAuthorSpace
            : null,
        extraAction: isPortrait
            ? null
            : HarmonyGlassCapsule(
                height: 38.0,
                width: 38.0,
                clearSurface: true,
                child: Center(child: ratioWidget()),
              ),
        showMore: true,
        onMore: () => _adapter.openMorePanel(context, onEdit: _onEdit),
      ),
    );
  }

  Widget _buildTabBar(bool isDark) {
    final cardBg = HarmonySurfaceTokens.cardBg(isDark);
    final borderColor = HarmonySurfaceTokens.cardBorder(isDark);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20.0)),
        border: Border(
          top: BorderSide(color: borderColor, width: 0.6),
          bottom: BorderSide(
            color: HarmonySurfaceTokens.divider(isDark),
            width: 0.5,
          ),
        ),
      ),
      child: SizedBox(
        height: 44.0,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6.0),
          child: DynTabBar(
            padding: EdgeInsets.zero,
            indicatorSize: TabBarIndicatorSize.tab,
            tabAlignment: TabAlignment.start,
            controller: _tabController,
            labelPadding: const EdgeInsets.symmetric(horizontal: 12.0),
            dividerColor: Colors.transparent,
            onTap: (int value) {
              if (!_tabController.indexIsChanging) {
                final positions = PrimaryScrollController.of(context).positions;
                if (positions.length == 1) {
                  final position = positions.single;
                  if (position.pixels >= position.maxScrollExtent) {
                    position.jumpTo(position.pixels);
                  }
                  switch (value) {
                    case 0:
                      _onRefresh(_adapter.refreshReposts());
                    case 1:
                      _onRefresh(_adapter.refreshReplies());
                    case 2:
                      _onRefresh(_adapter.refreshLikes());
                  }
                } else if (positions.length > 1) {
                  positions.elementAt(1).jumpTo(0.0);
                }
              }
            },
            tabs: DynType.values
                .map(
                  (DynType e) => Tab(
                    child: Obx(() {
                      final count = switch (e) {
                        DynType.repost => _adapter.repostCount.value,
                        DynType.reply => _adapter.replyCount.value,
                        DynType.like => _adapter.likeCount.value,
                      };
                      return Text(
                        '${e.label}${count < 0 ? '' : ' ${NumUtils.numFormat(count)}'}',
                        style: const TextStyle(
                          fontFeatures: HarmonyTypographyTokens.tabularFigures,
                        ),
                      );
                    }),
                  ),
                )
                .toList(growable: false),
          ),
        ),
      ),
    );
  }

  Widget _buildTabBody(bool isDark, [bool portrait = true]) {
    final cardBg = HarmonySurfaceTokens.cardBg(isDark);

    Widget reply = ColoredBox(
      color: cardBg,
      child: CustomScrollView(
        primary: true,
        key: const PageStorageKey<DynType>(DynType.reply),
        physics: ReloadScrollPhysics(
          controller: controller,
          parent: portrait ? platformAlwaysClampingPhysics : null,
        ),
        slivers: <Widget>[
          buildReplyHeader(portrait),
          Obx(() => replyList(controller.loadingState.value)),
        ],
      ),
    );
    if (!portrait) {
      reply = refreshIndicator(onRefresh: controller.onRefresh, child: reply);
    }

    final child = TabBarView(
      controller: _tabController,
      hitTestBehavior: HitTestBehavior.translucent,
      physics: const NeverScrollableScrollPhysics(),
      horizontalDragGestureRecognizer:
          CustomHorizontalDragGestureRecognizer.new,
      children: DynType.values
          .map(
            (DynType e) => switch (e) {
              DynType.repost => ColoredBox(
                color: cardBg,
                child: DynRepostPage(
                  isPortrait: portrait,
                  id: _adapter.dynItem.idStr,
                  controller: _adapter.repostController,
                ),
              ),
              DynType.reply => reply,
              DynType.like => ColoredBox(
                color: cardBg,
                child: DynLikePage(
                  isPortrait: portrait,
                  id: _adapter.dynItem.idStr,
                  controller: _adapter.likeController,
                ),
              ),
            },
          )
          .toList(growable: false),
    );

    if (portrait) {
      return Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          child,
          Positioned(
            left: 0.0,
            right: 0.0,
            top: displacement,
            child: RefreshIndicator_(isRefreshing: _isRefreshing),
          ),
        ],
      );
    }
    return child;
  }

  Widget _buildDynPanel(bool isDark, double topInset) {
    final cardBg = HarmonySurfaceTokens.cardBg(isDark);
    final borderColor = HarmonySurfaceTokens.cardBorder(isDark);
    // Unobstructed top clearance below ImmersiveDynamicHeader (`statusBar + 54`).
    final cardTopPadding = topInset + 54.0;

    return SliverToBoxWithOffsetAdapter(
      offset: cardTopPadding + 42.0,
      onVisibilityChanged: _adapter.showTitle.call,
      child: Builder(
        builder: (BuildContext ctx) {
          _scrollable = Scrollable.maybeOf(ctx);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10.0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(20.0),
                ),
                border: Border(
                  bottom: BorderSide(color: borderColor, width: 0.6),
                ),
                boxShadow: isDark
                    ? null
                    : const <BoxShadow>[
                        BoxShadow(
                          blurRadius: 12.0,
                          color: Color(0x0F0F172A),
                          offset: Offset(0.0, 3.0),
                        ),
                      ],
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(20.0),
                ),
                child: Padding(
                  padding: EdgeInsets.only(top: cardTopPadding),
                  child: DynamicPanel(
                    item: _adapter.dynItem,
                    isDetail: true,
                    isDetailPortraitW: isPortrait,
                    onSetPubSetting: _adapter.onSetPubSetting,
                    onEdit: _onEdit,
                    onSetReplySubject: _adapter.onSetReplySubject,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _headerSliverBuilder(
    BuildContext context,
    bool innerBoxIsScrolled,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    return <Widget>[_buildDynPanel(isDark, topInset)];
  }

  Widget _buildPortrait(bool isDark) {
    return DynLayout(
      left: NestedScrollView(
        scrollBehavior: const NoOverscrollIndicator(),
        headerSliverBuilder: _headerSliverBuilder,
        body: ScaffoldLayout(
          appBar: _buildTabBar(isDark),
          body: _buildTabBody(isDark),
        ),
      ),
    );
  }

  Widget _buildHorizontal(bool isDark) {
    final topInset = MediaQuery.paddingOf(context).top;
    return DynLayout(
      left: CustomScrollView(
        primary: true,
        slivers: <Widget>[
          ViewSliverSafeArea.bottom(sliver: _buildDynPanel(isDark, topInset)),
        ],
      ),
      right: Padding(
        padding: EdgeInsets.only(top: topInset + 54.0),
        child: MiniScaffold(
          body: ScaffoldLayout(
            appBar: _buildTabBar(isDark),
            body: _buildTabBody(isDark, false),
          ),
        ),
      ),
      ratio: _adapter.ratio,
    );
  }

  Widget _buildBottom(bool isDark) {
    if (!_adapter.showDynActionBar) {
      return fabButton;
    }

    final primary = colorScheme.primary;
    final outline = HarmonyTypographyTokens.metadata(isDark);
    final glassOn = HarmonyPlatform.glassEnabled.value;
    final btnStyle = ButtonStyle(
      tapTargetSize: MaterialTapTargetSize.padded,
      overlayColor: overlayColor(outline),
      foregroundColor: WidgetStatePropertyAll<Color>(outline),
      padding: const WidgetStatePropertyAll<EdgeInsets>(
        EdgeInsets.symmetric(horizontal: 14.0),
      ),
    );

    Widget textIconButton({
      required IconData icon,
      required String text,
      required DynamicStat? stat,
      required ValueChanged<Color> onPressed,
      IconData? activatedIcon,
    }) {
      final bool status;
      final String count;
      if (stat != null) {
        status = stat.status ?? false;
        count = stat.count != null ? NumUtils.numFormat(stat.count) : text;
      } else {
        status = false;
        count = text;
      }
      final color = status ? primary : outline;
      final iconWidget = Icon(
        status ? (activatedIcon ?? icon) : icon,
        size: 16.0,
        color: color,
      );
      return TextButton.icon(
        icon: iconWidget,
        style: btnStyle,
        onPressed: () => onPressed(color),
        label: Text(
          count,
          style: TextStyle(
            color: color,
            fontSize: 12.5,
            fontWeight: status ? FontWeight.w600 : FontWeight.w500,
            fontFeatures: HarmonyTypographyTokens.tabularFigures,
          ),
        ),
      );
    }

    final dynItem = _adapter.dynItem;
    final moduleStat = dynItem.modules.moduleStat;

    return Builder(
      builder: (BuildContext ctx) {
        final padding = MediaQuery.viewPaddingOf(ctx);
        Widget actionBar = DecoratedBox(
          decoration: BoxDecoration(
            color: glassOn
                ? HarmonySurfaceTokens.glassBg(isDark)
                : HarmonySurfaceTokens.cardBg(isDark),
            border: Border(
              top: BorderSide(
                color: HarmonySurfaceTokens.divider(isDark),
                width: 0.6,
              ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.only(bottom: padding.bottom),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Builder(
                    builder: (BuildContext btnContext) {
                      return textIconButton(
                        icon: FontAwesomeIcons.shareFromSquare,
                        text: '转发',
                        stat: moduleStat?.forward,
                        onPressed: (_) => _adapter.openRepostSheet(
                          ctx,
                          onForwarded: btnContext.refresh,
                        ),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: textIconButton(
                    icon: CustomIcons.share_node,
                    text: '分享',
                    stat: null,
                    onPressed: (_) => _adapter.shareDynamic(),
                  ),
                ),
                Expanded(
                  child: textIconButton(
                    icon: FontAwesomeIcons.comment,
                    text: '评论',
                    stat: moduleStat?.comment,
                    onPressed: _jumpToComment,
                  ),
                ),
                Expanded(
                  child: Builder(
                    builder: (BuildContext likeContext) {
                      return textIconButton(
                        icon: FontAwesomeIcons.thumbsUp,
                        activatedIcon: FontAwesomeIcons.solidThumbsUp,
                        text: '点赞',
                        stat: moduleStat?.like,
                        onPressed: (Color iconColor) =>
                            _adapter.toggleLikeDynamic(
                              currentlyLiked: iconColor == primary,
                              onUpdated: likeContext.refresh,
                            ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );

        if (glassOn) {
          actionBar = ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: HarmonySurfaceTokens.glassCapsuleBlurSigma,
                sigmaY: HarmonySurfaceTokens.glassCapsuleBlurSigma,
              ),
              child: actionBar,
            ),
          );
        }

        return Padding(
          padding: EdgeInsets.only(left: padding.left, right: padding.right),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(
                  right: kFloatingActionButtonMargin,
                  bottom: kFloatingActionButtonMargin,
                ),
                child: replyButton,
              ),
              actionBar,
            ],
          ),
        );
      },
    );
  }

  /// Editorial comment header with segmented `最热 / 最新` sort pill ported from
  /// `DynamicDetail.ets` (`5a045bc`).
  @override
  Widget buildReplyHeader([bool isPortrait = true]) {
    final isDark = theme.brightness == Brightness.dark;
    final accent = colorScheme.primary;
    final cardBg = HarmonySurfaceTokens.cardBg(isDark);
    final insetBg = HarmonySurfaceTokens.insetBg(isDark);
    final borderColor = HarmonySurfaceTokens.cardBorder(isDark);
    final mutedText = HarmonyTypographyTokens.metadata(isDark);

    Widget sortPillChip({
      required String label,
      required bool active,
      required VoidCallback onTap,
    }) {
      return HarmonyPressable(
        onTap: onTap,
        pressedScale: HarmonyMotionTokens.pressScaleButton,
        pressedOpacity: 0.75,
        semanticLabel: label,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: active
                ? (isDark
                      ? HarmonySurfaceTokens.accentTint(accent, true)
                      : cardBg)
                : Colors.transparent,
            borderRadius: const BorderRadius.all(Radius.circular(13.0)),
          ),
          child: SizedBox(
            height: 26.0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11.0),
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.0,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? accent : mutedText,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final headerContent = Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 10.0, 16.0, 10.0),
      child: Obx(() {
        final sortType = _adapter.sortType.value;
        final isHot = sortType == ReplySortType.hot;
        final isTime = sortType == ReplySortType.time;
        final count = _adapter.replyCount.value;

        return Row(
          children: <Widget>[
            Text(
              sortType.desc,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: HarmonyTypographyTokens.primary(isDark),
              ),
            ),
            if (count >= 0) ...<Widget>[
              const SizedBox(width: 8.0),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: insetBg,
                  borderRadius: const BorderRadius.all(Radius.circular(10.0)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.0,
                    vertical: 2.0,
                  ),
                  child: Text(
                    NumUtils.numFormat(count),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: mutedText,
                      fontFeatures: HarmonyTypographyTokens.tabularFigures,
                    ),
                  ),
                ),
              ),
            ],
            const Spacer(),
            if (isHot || isTime)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: insetBg,
                  borderRadius: const BorderRadius.all(Radius.circular(15.0)),
                  border: Border.all(color: borderColor, width: 0.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2.0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      sortPillChip(
                        label: '最热',
                        active: isHot,
                        onTap: () =>
                            _adapter.selectReplySort(ReplySortType.hot),
                      ),
                      const SizedBox(width: 2.0),
                      sortPillChip(
                        label: '最新',
                        active: isTime,
                        onTap: () =>
                            _adapter.selectReplySort(ReplySortType.time),
                      ),
                    ],
                  ),
                ),
              )
            else
              HarmonyPressable(
                onTap: _adapter.toggleReplySort,
                pressedScale: HarmonyMotionTokens.pressScaleButton,
                semanticLabel: '切换评论排序',
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: insetBg,
                    borderRadius: const BorderRadius.all(Radius.circular(13.0)),
                    border: Border.all(color: borderColor, width: 0.5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10.0,
                      vertical: 4.0,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.sort_rounded, size: 15.0, color: accent),
                        const SizedBox(width: 4.0),
                        Text(
                          sortType.descShort,
                          style: TextStyle(
                            fontSize: 12.0,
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
        );
      }),
    );

    return SliverFloatingHeaderWidget(
      backgroundColor: cardBg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          headerContent,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Divider(
              height: 0.5,
              thickness: 0.5,
              color: HarmonySurfaceTokens.divider(isDark),
            ),
          ),
        ],
      ),
    );
  }
}
