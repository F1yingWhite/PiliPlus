import 'dart:async' show Timer;
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:PiliPlus/common/skeleton/video_reply.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/harmony/features/reply_share/harmony_reply_share_model.dart';
import 'package:PiliPlus/harmony/features/reply_share/harmony_reply_share_sheet.dart';
import 'package:PiliPlus/harmony/features/reply_tree/harmony_reply_thread_guides.dart';
import 'package:PiliPlus/harmony/features/reply_tree/harmony_reply_thread_sticky_bar.dart';
import 'package:PiliPlus/harmony/features/reply_tree/harmony_reply_tree.dart';
import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/motion/harmony_motion.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliPlus/pages/video/reply_reply/controller.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// HarmonyOS sub-reply thread sheet built on PiliPlus's real
/// [VideoReplyReplyController].
///
/// Renders sub-replies as our DFS [HarmonyReplyTree] with:
/// - Crisp [HarmonyReplyThreadGuides] (continuous vertical ancestor rails +
///   rounded L-shaped branch connectors + tap-to-collapse);
/// - Pinned [HarmonyReplyThreadStickyBar] (live reading & load progress, parent
///   context / jump-to-parent pill, dialogue mode switch pill, sort toggle);
/// - Collapsible subtrees with exact hidden-descendant counts;
/// - Direct button on the root reply and every sub-reply to open
///   [HarmonyReplyShareSheet].
class HarmonyReplyThreadSheet extends StatefulWidget {
  const HarmonyReplyThreadSheet({
    super.key,
    required this.oid,
    required this.rpid,
    required this.replyType,
    this.id,
    this.dialog,
    this.firstFloor,
    this.upMid,
    this.initialShowTree = true,
    this.sourceCover = '',
    this.sourceTitle = '',
    this.sourceUpName = '',
    this.shareLink,
    this.controller,
  });

  final int oid;
  final int rpid;
  final int replyType;
  final int? id;
  final int? dialog;
  final ReplyInfo? firstFloor;
  final Int64? upMid;
  final bool initialShowTree;
  final String sourceCover;
  final String sourceTitle;
  final String sourceUpName;
  final String? shareLink;

  /// Optional caller-owned [VideoReplyReplyController]. When omitted, the sheet
  /// creates and disposes its own tagged instance.
  final VideoReplyReplyController? controller;

  /// Presents [HarmonyReplyThreadSheet] as a frosted HarmonyOS modal bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required int oid,
    required int rpid,
    required int replyType,
    int? id,
    int? dialog,
    ReplyInfo? firstFloor,
    Int64? upMid,
    bool initialShowTree = true,
    String sourceCover = '',
    String sourceTitle = '',
    String sourceUpName = '',
    String? shareLink,
    VideoReplyReplyController? controller,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8A000000),
      builder: (BuildContext ctx) => HarmonyReplyThreadSheet(
        oid: oid,
        rpid: rpid,
        replyType: replyType,
        id: id,
        dialog: dialog,
        firstFloor: firstFloor,
        upMid: upMid,
        initialShowTree: initialShowTree,
        sourceCover: sourceCover,
        sourceTitle: sourceTitle,
        sourceUpName: sourceUpName,
        shareLink: shareLink,
        controller: controller,
      ),
    );
  }

  @override
  State<HarmonyReplyThreadSheet> createState() =>
      _HarmonyReplyThreadSheetState();
}

class _HarmonyReplyThreadSheetState extends State<HarmonyReplyThreadSheet> {
  late final VideoReplyReplyController _controller;
  late final bool _ownsController;
  late final String _tag;
  final ScrollController _scrollController = ScrollController();

  final Map<int, GlobalKey> _rowKeys = <int, GlobalKey>{};
  Set<int> _collapsedRpids = <int>{};
  late bool _showReplyTree;
  late int _dialogueId;
  int _lastDialogueId = 0;

  double _readingProgress = 0.0;
  int _focusedParentRpid = 0;
  String? _focusedParentName;
  int? _focusedDepth;
  int _jumpHighlightRpid = 0;
  Timer? _highlightTimer;

  @override
  void initState() {
    super.initState();
    _dialogueId = widget.dialog ?? 0;
    _lastDialogueId = _dialogueId;
    _showReplyTree = widget.initialShowTree && _dialogueId == 0;
    _tag = Utils.makeHeroTag(
      'harmony_reply_tree_${widget.oid}_${widget.rpid}_${widget.dialog}',
    );

    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = Get.put(
        VideoReplyReplyController(
          hasRoot: widget.firstFloor != null,
          id: widget.id,
          oid: widget.oid,
          rpid: widget.rpid,
          dialog: widget.dialog,
          replyType: widget.replyType,
        ),
        tag: _tag,
      );
      _ownsController = true;
    }

    _scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    if (_ownsController) {
      Get.delete<VideoReplyReplyController>(tag: _tag);
    }
    super.dispose();
  }

  ReplyInfo? get _rootReply =>
      widget.firstFloor ?? _controller.firstFloor.value;

  Int64? get _effectiveUpMid => widget.upMid ?? _controller.upMid;

  int get _effectiveRootRpid => _rootReply?.id.toInt() ?? widget.rpid;

  GlobalKey _keyForRpid(int rpid) =>
      _rowKeys.putIfAbsent(rpid, () => GlobalKey(debugLabel: 'reply_$rpid'));

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final maxExtent = position.maxScrollExtent;
    final nextProgress = maxExtent > 0.0
        ? (position.pixels / maxExtent).clamp(0.0, 1.0)
        : 0.0;
    if ((nextProgress - _readingProgress).abs() >= 0.01) {
      setState(() => _readingProgress = nextProgress);
    }
    if (maxExtent > 0.0 &&
        position.pixels >= maxExtent - 280.0 &&
        !_controller.isLoading &&
        !_controller.isEnd &&
        _dialogueId == 0) {
      _controller.onLoadMore();
    }
  }

  void _toggleTreeView(List<ReplyInfo> rawReplies) {
    if (_dialogueId > 0) {
      setState(() {
        _dialogueId = 0;
        _showReplyTree = true;
      });
      return;
    }

    if (_showReplyTree) {
      setState(() => _showReplyTree = false);
      return;
    }

    // Switching into tree view: offer full-load fetch when more pages exist,
    // matching PiliPlus & ReplyThreadPanel.ets while immediately displaying the
    // DFS tree of already loaded replies.
    if (!_controller.isEnd && !_controller.inFetchReply) {
      final totalCount = math.max(_controller.count.value, rawReplies.length);
      final remainCount = math.max(0, totalCount - rawReplies.length);
      final remainPages = (remainCount / 20).ceil();
      if (_controller.foldCard != null || remainPages < 5) {
        _controller.nextReplyRound();
      } else {
        showConfirmDialog(
          context: context,
          title: const Text('是否加载全部评论以构建完整回复树？'),
          content: const Text('这将消耗一定流量\n且可能导致IP或账号风控'),
          onConfirm: _controller.nextReplyRound,
        );
      }
    }

    setState(() => _showReplyTree = true);
  }

  void _toggleDialogueMode(List<ReplyInfo> rawReplies) {
    if (_dialogueId > 0) {
      setState(() {
        _dialogueId = 0;
        _focusedParentRpid = 0;
        _focusedParentName = null;
        _focusedDepth = null;
      });
      return;
    }

    var candidate = _lastDialogueId;
    if (candidate <= 0) {
      for (final reply in rawReplies) {
        final d = reply.dialog.toInt();
        if (d > 0 && d != reply.id.toInt()) {
          candidate = d;
          break;
        }
      }
    }
    if (candidate <= 0) {
      SmartDialog.showToast('当前回复暂无可切换的对话链');
      return;
    }
    _enterDialogue(candidate);
  }

  void _enterDialogue(int dialogRpid) {
    if (dialogRpid <= 0) return;
    setState(() {
      _dialogueId = dialogRpid;
      _lastDialogueId = dialogRpid;
      _focusedParentRpid = 0;
      _focusedParentName = null;
      _focusedDepth = null;
    });
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0.0,
        duration: HarmonyMotionTokens.duration(
          HarmonyMotionTokens.content,
          reduced: HarmonyMotionTokens.isReduced(context),
        ),
        curve: HarmonyMotionTokens.frictionCurve,
      );
    }
  }

  void _toggleBranch(int rpid) {
    setState(() {
      _collapsedRpids = HarmonyReplyTree.toggleCollapsed(_collapsedRpids, rpid);
    });
  }

  void _updateParentContext(
    ReplyInfo reply,
    HarmonyReplyTreeSnapshot? snapshot,
  ) {
    final rpid = reply.id.toInt();
    final meta = snapshot?.meta[rpid];
    final parentRpid = meta != null && meta.parentRpid > 0
        ? meta.parentRpid
        : reply.parent.toInt();
    if (parentRpid <= 0 || parentRpid == _effectiveRootRpid) {
      if (_focusedParentRpid != 0) {
        setState(() {
          _focusedParentRpid = 0;
          _focusedParentName = null;
          _focusedDepth = null;
        });
      }
      return;
    }
    final parentName =
        snapshot?.parentNameOf(reply, rootRpid: _effectiveRootRpid) ?? '';
    setState(() {
      _focusedParentRpid = parentRpid;
      _focusedParentName = parentName.isNotEmpty ? parentName : null;
      _focusedDepth = meta?.depth;
    });
  }

  void _jumpToRpid(int targetRpid) {
    if (targetRpid <= 0) {
      SmartDialog.showToast('父评论可能已被删除或尚未加载');
      return;
    }
    final key = _rowKeys[targetRpid];
    final targetContext = key?.currentContext;
    if (targetContext == null) {
      SmartDialog.showToast('父评论不在当前可见分支中');
      return;
    }
    _flashHighlight(targetRpid);
    Scrollable.ensureVisible(
      targetContext,
      alignment: 0.22,
      duration: HarmonyMotionTokens.duration(
        HarmonyMotionTokens.navigation,
        reduced: HarmonyMotionTokens.isReduced(context),
      ),
      curve: HarmonyMotionTokens.frictionCurve,
    );
  }

  void _jumpToParentOf(
    ReplyInfo reply,
    List<ReplyInfo> visible,
    HarmonyReplyTreeSnapshot? snapshot,
  ) {
    final rpid = reply.id.toInt();
    final idx = visible.indexWhere((ReplyInfo r) => r.id.toInt() == rpid);
    if (idx < 0) return;

    final parentIdx = HarmonyReplyTree.findParentIndexInVisible(
      visible,
      idx,
      metaMap: snapshot?.meta,
    );
    if (parentIdx < 0) {
      final rootId = _effectiveRootRpid;
      final metaParent =
          snapshot?.meta[rpid]?.parentRpid ?? reply.parent.toInt();
      if (metaParent == rootId && _rootReply != null) {
        _jumpToRpid(rootId);
        return;
      }
      SmartDialog.showToast('父评论可能已被删除或尚未加载');
      return;
    }

    final parentReply = visible[parentIdx];
    _updateParentContext(reply, snapshot);
    _jumpToRpid(parentReply.id.toInt());
  }

  void _flashHighlight(int rpid) {
    _highlightTimer?.cancel();
    setState(() => _jumpHighlightRpid = rpid);
    _highlightTimer = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      if (_jumpHighlightRpid == rpid) {
        setState(() => _jumpHighlightRpid = 0);
      }
    });
  }

  void _openShareSheet(ReplyInfo reply) {
    final data = HarmonyReplyShareData.fromReplyInfo(
      reply,
      upMid: _effectiveUpMid?.toInt(),
      sourceCover: widget.sourceCover,
      sourceTitle: widget.sourceTitle,
      sourceUpName: widget.sourceUpName,
      shareLink: widget.shareLink,
    );
    HarmonyReplyShareSheet.show(context, data: data);
  }

  int _rawIndexOf(List<ReplyInfo> rawReplies, ReplyInfo target) {
    final targetId = target.id;
    return rawReplies.indexWhere((ReplyInfo r) => r.id == targetId);
  }

  void _handleSortToggle() {
    if (_showReplyTree || _dialogueId > 0) {
      SmartDialog.showToast('树状与对话视图按时间顺序排列，切回列表可切换排序');
      return;
    }
    _controller.queryBySort();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final glassOn = HarmonyPlatform.glassEnabled.value;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    const sheetRadius = BorderRadius.vertical(
      top: Radius.circular(HarmonySurfaceTokens.radiusGroup),
    );
    final sheetBg = HarmonySurfaceTokens.sheetBg(isDark, glassOn: glassOn);

    final body = Column(
      children: <Widget>[
        _buildTopHeader(isDark: isDark),
        Expanded(
          child: Obx(() {
            final loadingState = _controller.loadingState.value;
            final rootReply = _rootReply;
            final count = _controller.count.value;
            final progress = _controller.progress.value;
            final sortLabel = _controller.sortType.value.label;
            final controllerTreeReady = _controller.replyTree.value != null;
            final rawReplies = loadingState.dataOrNull ?? const <ReplyInfo>[];

            final hasDialogueCandidate = rawReplies.any(
              (ReplyInfo r) => r.dialog.toInt() > 0 && r.dialog != r.id,
            );

            HarmonyReplyTreeSnapshot? treeSnapshot;
            late final List<ReplyInfo> visibleReplies;
            if (_dialogueId > 0) {
              visibleReplies = HarmonyReplyTree.buildDialogueReplies(
                rootRpid: _effectiveRootRpid,
                dialogRpid: _dialogueId,
                replies: rawReplies,
              );
            } else if (_showReplyTree) {
              final removedIntMap = <int, ReplyInfo>{
                for (final entry in _controller.removedReply.entries)
                  entry.key.toInt(): entry.value,
              };
              treeSnapshot = HarmonyReplyTree.build(
                rootRpid: _effectiveRootRpid,
                replies: rawReplies,
                collapsedRpids: _collapsedRpids,
                synthesizeDeleted: true,
                removedReplies: removedIntMap,
              );
              visibleReplies = treeSnapshot.visible;
            } else {
              visibleReplies = rawReplies;
            }

            final effectiveTotal = count >= 0
                ? math.max(count, rawReplies.length)
                : rawReplies.length;
            final showLoadProgress =
                _dialogueId == 0 &&
                !controllerTreeReady &&
                (_controller.inFetchReply ||
                    (!_controller.isEnd && progress > 0.0 && progress < 1.0));

            final stickyBar = HarmonyReplyThreadStickyBar(
              totalCount: effectiveTotal,
              loadedCount: _dialogueId > 0
                  ? visibleReplies.length
                  : rawReplies.length,
              showReplyTree: _showReplyTree,
              isDialogueMode: _dialogueId > 0,
              canToggleDialogue: hasDialogueCandidate || _lastDialogueId > 0,
              showLoadProgress: showLoadProgress,
              loadProgress: progress,
              readingProgress: _readingProgress,
              sortLabel: sortLabel,
              parentContextName: _focusedParentName,
              parentContextDepth: _focusedDepth,
              onTapTreeToggle: () => _toggleTreeView(rawReplies),
              onTapDialogueToggle: () => _toggleDialogueMode(rawReplies),
              onTapJumpToParent: _focusedParentRpid > 0
                  ? () => _jumpToRpid(_focusedParentRpid)
                  : null,
              onTapSortToggle: _handleSortToggle,
            );

            return refreshIndicator(
              onRefresh: _controller.onRefresh,
              child: CustomScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: <Widget>[
                  if (_dialogueId == 0 && rootReply != null)
                    SliverToBoxAdapter(
                      child: _buildRootReplySection(
                        rootReply: rootReply,
                        isDark: isDark,
                        accent: accent,
                      ),
                    ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: HarmonyReplyThreadStickyHeaderDelegate(
                      bar: stickyBar,
                    ),
                  ),
                  _buildRepliesSliver(
                    loadingState: loadingState,
                    rawReplies: rawReplies,
                    visibleReplies: visibleReplies,
                    treeSnapshot: treeSnapshot,
                    isDark: isDark,
                    accent: accent,
                  ),
                ],
              ),
            );
          }),
        ),
        _buildBottomReplyBar(
          isDark: isDark,
          accent: accent,
          bottomInset: bottomInset,
        ),
      ],
    );

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: HarmonyLayoutTokens.readingMaxWidth,
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
        ),
        child: ClipRRect(
          borderRadius: sheetRadius,
          child: glassOn
              ? BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: HarmonySurfaceTokens.dockBlurSigma,
                    sigmaY: HarmonySurfaceTokens.dockBlurSigma,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: sheetBg,
                      borderRadius: sheetRadius,
                      border: Border(
                        top: BorderSide(
                          color: HarmonySurfaceTokens.glassBorder(isDark),
                          width: 0.75,
                        ),
                      ),
                    ),
                    child: body,
                  ),
                )
              : DecoratedBox(
                  decoration: BoxDecoration(
                    color: sheetBg,
                    borderRadius: sheetRadius,
                  ),
                  child: body,
                ),
        ),
      ),
    );
  }

  Widget _buildTopHeader({required bool isDark}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: HarmonySurfaceTokens.divider(isDark),
            width: 0.5,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16.0, 8.0, 12.0, 8.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                color: HarmonyTypographyTokens.muted(
                  isDark,
                ).withValues(alpha: 0.45),
                borderRadius: const BorderRadius.all(Radius.circular(2.0)),
              ),
              child: const SizedBox(width: 36.0, height: 4.0),
            ),
            const SizedBox(height: 8.0),
            Row(
              children: <Widget>[
                if (_dialogueId > 0) ...<Widget>[
                  HarmonyPressable(
                    onTap: () => setState(() => _dialogueId = 0),
                    pressedScale: HarmonyMotionTokens.pressScaleIcon,
                    semanticLabel: '返回全部评论',
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: HarmonySurfaceTokens.insetBg(isDark),
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox(
                        width: 30.0,
                        height: 30.0,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          size: 16.0,
                          color: HarmonyTypographyTokens.primary(isDark),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8.0),
                ],
                Text(
                  _dialogueId > 0 ? '对话列表' : '评论详情',
                  style: TextStyle(
                    fontSize: HarmonyTypographyTokens.title,
                    fontWeight: FontWeight.w700,
                    color: HarmonyTypographyTokens.primary(isDark),
                  ),
                ),
                const SizedBox(width: 8.0),
                Obx(() {
                  final count = _controller.count.value;
                  if (_dialogueId > 0 || count <= 0) {
                    return const SizedBox.shrink();
                  }
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      color: HarmonySurfaceTokens.insetBg(isDark),
                      borderRadius: const BorderRadius.all(
                        Radius.circular(9.0),
                      ),
                      border: Border.all(
                        color: HarmonySurfaceTokens.cardBorder(isDark),
                        width: 0.5,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7.0,
                        vertical: 2.0,
                      ),
                      child: Text(
                        NumUtils.numFormat(count),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          fontFeatures: HarmonyTypographyTokens.tabularFigures,
                          color: HarmonyTypographyTokens.metadata(isDark),
                        ),
                      ),
                    ),
                  );
                }),
                const Spacer(),
                HarmonyPressable(
                  onTap: () => Navigator.of(context).maybePop(),
                  pressedScale: HarmonyMotionTokens.pressScaleIcon,
                  semanticLabel: '关闭评论详情',
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: HarmonySurfaceTokens.insetBg(isDark),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: HarmonySurfaceTokens.cardBorder(isDark),
                        width: 0.5,
                      ),
                    ),
                    child: SizedBox(
                      width: 32.0,
                      height: 32.0,
                      child: Icon(
                        Icons.close_rounded,
                        size: 18.0,
                        color: HarmonyTypographyTokens.secondary(isDark),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRootReplySection({
    required ReplyInfo rootReply,
    required bool isDark,
    required Color accent,
  }) {
    final rootRpid = rootReply.id.toInt();
    final highlighted = _jumpHighlightRpid == rootRpid;
    return AnimatedContainer(
      key: _keyForRpid(rootRpid),
      duration: HarmonyMotionTokens.duration(
        HarmonyMotionTokens.content,
        reduced: HarmonyMotionTokens.isReduced(context),
      ),
      color: highlighted
          ? HarmonySurfaceTokens.accentTint(accent, isDark)
          : Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ReplyItemGrpc(
            replyItem: rootReply,
            replyLevel: 2,
            needsDivider: false,
            onReply: (ReplyInfo item) => _controller.onReply(item, index: -1),
            upMid: _effectiveUpMid,
            onCheckReply: _controller.onCheckReply,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(56.0, 0.0, 14.0, 10.0),
            child: Wrap(
              spacing: 8.0,
              runSpacing: 6.0,
              children: <Widget>[
                _buildInlineActionChip(
                  icon: Icons.share_outlined,
                  label: '分享卡片',
                  isDark: isDark,
                  accent: accent,
                  onTap: () => _openShareSheet(rootReply),
                ),
              ],
            ),
          ),
          ColoredBox(
            color: HarmonySurfaceTokens.pageBg(isDark),
            child: const SizedBox(height: 6.0),
          ),
        ],
      ),
    );
  }

  Widget _buildRepliesSliver({
    required LoadingState<List<ReplyInfo>?> loadingState,
    required List<ReplyInfo> rawReplies,
    required List<ReplyInfo> visibleReplies,
    required HarmonyReplyTreeSnapshot? treeSnapshot,
    required bool isDark,
    required Color accent,
  }) {
    switch (loadingState) {
      case Loading():
        return const SliverPrototypeExtentList(
          prototypeItem: VideoReplySkeleton(),
          delegate: SliverSingleChildDelegate(
            count: 6,
            child: VideoReplySkeleton(),
          ),
        );
      case Error(:final errMsg):
        return HttpError(errMsg: errMsg, onReload: _controller.onReload);
      case Success():
        if (visibleReplies.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 48.0),
              child: Center(
                child: Text(
                  _dialogueId > 0 ? '该对话暂无更多回复' : '还没有相关回复',
                  style: TextStyle(
                    fontSize: 13.0,
                    color: HarmonyTypographyTokens.muted(isDark),
                  ),
                ),
              ),
            ),
          );
        }

        return SliverList(
          delegate: SliverChildBuilderDelegate((
            BuildContext context,
            int index,
          ) {
            if (index == visibleReplies.length) {
              return _buildFooter(
                rawCount: rawReplies.length,
                isDark: isDark,
                accent: accent,
              );
            }
            final reply = visibleReplies[index];
            return _buildSubReplyRow(
              reply: reply,
              rawReplies: rawReplies,
              visibleReplies: visibleReplies,
              treeSnapshot: treeSnapshot,
              isDark: isDark,
              accent: accent,
            );
          }, childCount: visibleReplies.length + 1),
        );
    }
  }

  Widget _buildSubReplyRow({
    required ReplyInfo reply,
    required List<ReplyInfo> rawReplies,
    required List<ReplyInfo> visibleReplies,
    required HarmonyReplyTreeSnapshot? treeSnapshot,
    required bool isDark,
    required Color accent,
  }) {
    final rpid = reply.id.toInt();
    final inTreeMode = _showReplyTree && _dialogueId == 0;
    final meta = inTreeMode ? treeSnapshot?.metaOf(rpid) : null;
    final highlighted =
        (_jumpHighlightRpid > 0 && _jumpHighlightRpid == rpid) ||
        (widget.id != null && widget.id == rpid);

    final Widget content;
    if (meta != null && meta.isDeletedPlaceholder) {
      content = _buildDeletedPlaceholderCard(
        reply: reply,
        meta: meta,
        isDark: isDark,
        accent: accent,
      );
    } else {
      final rawIdx = _rawIndexOf(rawReplies, reply);
      final parentName = inTreeMode
          ? (treeSnapshot?.parentNameOf(reply, rootRpid: _effectiveRootRpid) ??
                '')
          : '';
      final hasVisibleParent =
          meta != null &&
          meta.parentRpid > 0 &&
          meta.parentRpid != _effectiveRootRpid;
      final canEnterDialogue =
          _dialogueId == 0 &&
          reply.dialog.toInt() > 0 &&
          reply.dialog != reply.id;

      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ReplyItemGrpc(
            replyItem: reply,
            replyLevel: _dialogueId > 0 ? 3 : 2,
            needsDivider: false,
            upMid: _effectiveUpMid,
            onCheckReply: _controller.onCheckReply,
            onReply: rawIdx >= 0
                ? (ReplyInfo target) =>
                      _controller.onReply(target, index: rawIdx)
                : null,
            onDelete: rawIdx >= 0
                ? (ReplyInfo target, int? subIndex) =>
                      _controller.onRemove(rawIdx, target, subIndex)
                : null,
            dialogueCallback: _dialogueId > 0
                ? (ReplyInfo item) =>
                      _jumpToParentOf(item, visibleReplies, treeSnapshot)
                : (ReplyInfo item) => _enterDialogue(item.dialog.toInt()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(52.0, 0.0, 12.0, 8.0),
            child: Wrap(
              spacing: 8.0,
              runSpacing: 6.0,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (meta != null && meta.hasChildren)
                  _buildInlineActionChip(
                    icon: meta.collapsed
                        ? Icons.unfold_more_rounded
                        : Icons.unfold_less_rounded,
                    label: meta.collapsed
                        ? '展开 ${meta.collapsedCount} 条评论'
                        : '折叠分支',
                    emphasized: meta.collapsed,
                    isDark: isDark,
                    accent: accent,
                    onTap: () => _toggleBranch(rpid),
                  ),
                if (hasVisibleParent || _dialogueId > 0)
                  _buildInlineActionChip(
                    icon: Icons.north_rounded,
                    label: parentName.isNotEmpty ? '回复 @$parentName' : '跳转父评论',
                    isDark: isDark,
                    accent: accent,
                    onTap: () =>
                        _jumpToParentOf(reply, visibleReplies, treeSnapshot),
                  ),
                if (canEnterDialogue)
                  _buildInlineActionChip(
                    icon: Icons.forum_outlined,
                    label: '查看对话',
                    isDark: isDark,
                    accent: accent,
                    onTap: () => _enterDialogue(reply.dialog.toInt()),
                  ),
                _buildInlineActionChip(
                  icon: Icons.share_outlined,
                  label: '分享卡片',
                  isDark: isDark,
                  accent: accent,
                  onTap: () => _openShareSheet(reply),
                ),
              ],
            ),
          ),
        ],
      );
    }

    Widget row = inTreeMode && meta != null
        ? HarmonyReplyThreadGuides(
            meta: meta,
            collapsible: meta.hasChildren,
            onTapGuide: meta.hasChildren ? () => _toggleBranch(rpid) : null,
            showBottomDivider: true,
            child: content,
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: HarmonySurfaceTokens.divider(isDark),
                  width: 0.5,
                ),
              ),
            ),
            child: content,
          );

    // Track active nested branch context for the sticky bar's jump-to-parent pill,
    // and support left-swipe on nested replies to jump directly to the parent row.
    if (inTreeMode && meta != null && meta.treeDepth > 0) {
      row = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _updateParentContext(reply, treeSnapshot),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: (DragEndDetails details) {
            final vx = details.primaryVelocity ?? 0.0;
            if (vx < -280.0) {
              _jumpToParentOf(reply, visibleReplies, treeSnapshot);
            }
          },
          child: row,
        ),
      );
    }

    return AnimatedContainer(
      key: _keyForRpid(rpid),
      duration: HarmonyMotionTokens.duration(
        HarmonyMotionTokens.content,
        reduced: HarmonyMotionTokens.isReduced(context),
      ),
      color: highlighted
          ? HarmonySurfaceTokens.accentTint(accent, isDark)
          : Colors.transparent,
      child: row,
    );
  }

  Widget _buildDeletedPlaceholderCard({
    required ReplyInfo reply,
    required HarmonyReplyTreeMeta meta,
    required bool isDark,
    required Color accent,
  }) {
    final rpid = reply.id.toInt();
    final name = HarmonyReplyTree.authorNameOf(reply);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10.0, 10.0, 14.0, 10.0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: HarmonySurfaceTokens.insetBg(isDark),
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusControl),
          ),
          border: Border.all(
            color: HarmonySurfaceTokens.cardBorder(isDark),
            width: 0.6,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.remove_circle_outline_rounded,
                size: 16.0,
                color: HarmonyTypographyTokens.muted(isDark),
              ),
              const SizedBox(width: 8.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name.isNotEmpty ? name : '已删除评论',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: HarmonyTypographyTokens.metadata(isDark),
                      ),
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      '原评论已被删除，以下为关联回复',
                      style: TextStyle(
                        fontSize: 12.0,
                        color: HarmonyTypographyTokens.muted(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              if (meta.hasChildren) ...<Widget>[
                const SizedBox(width: 8.0),
                _buildInlineActionChip(
                  icon: meta.collapsed
                      ? Icons.unfold_more_rounded
                      : Icons.unfold_less_rounded,
                  label: meta.collapsed ? '展开 ${meta.collapsedCount} 条' : '折叠',
                  emphasized: meta.collapsed,
                  isDark: isDark,
                  accent: accent,
                  onTap: () => _toggleBranch(rpid),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInlineActionChip({
    required IconData icon,
    required String label,
    required bool isDark,
    required Color accent,
    required VoidCallback onTap,
    bool emphasized = false,
  }) {
    final fg = emphasized ? accent : HarmonyTypographyTokens.secondary(isDark);
    return HarmonyPressable(
      onTap: onTap,
      pressedScale: HarmonyMotionTokens.pressScaleButton,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: emphasized
              ? HarmonySurfaceTokens.accentTint(accent, isDark)
              : HarmonySurfaceTokens.insetBg(isDark),
          borderRadius: const BorderRadius.all(
            Radius.circular(HarmonySurfaceTokens.radiusPill),
          ),
          border: Border.all(
            color: emphasized
                ? HarmonySurfaceTokens.accentBorder(accent, isDark)
                : HarmonySurfaceTokens.cardBorder(isDark),
            width: 0.6,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 4.0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 13.0, color: fg),
              const SizedBox(width: 4.0),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: emphasized ? FontWeight.w600 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooter({
    required int rawCount,
    required bool isDark,
    required Color accent,
  }) {
    final fold = _controller.foldCard;
    if (fold != null && _dialogueId == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16.0),
        child: Center(
          child: HarmonyPressable(
            onTap: _controller.loadFoldList,
            pressedScale: HarmonyMotionTokens.pressScaleButton,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: HarmonySurfaceTokens.accentTint(accent, isDark),
                borderRadius: const BorderRadius.all(
                  Radius.circular(HarmonySurfaceTokens.radiusPill),
                ),
                border: Border.all(
                  color: HarmonySurfaceTokens.accentBorder(accent, isDark),
                  width: 0.7,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 7.0,
                ),
                child: Text(
                  fold.bottomText,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_controller.inFetchReply || _controller.isLoading) {
      final total = math.max(_controller.count.value, rawCount);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 16.0,
              height: 16.0,
              child: CircularProgressIndicator(strokeWidth: 2.0, color: accent),
            ),
            const SizedBox(width: 8.0),
            Text(
              _controller.inFetchReply ? '正在加载全部回复 ($rawCount/$total)' : '加载中…',
              style: TextStyle(
                fontSize: 12.0,
                fontFeatures: HarmonyTypographyTokens.tabularFigures,
                color: HarmonyTypographyTokens.metadata(isDark),
              ),
            ),
          ],
        ),
      );
    }

    if (!_controller.isEnd && _dialogueId == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16.0),
        child: Center(
          child: HarmonyPressable(
            onTap: _controller.onLoadMore,
            pressedScale: HarmonyMotionTokens.pressScaleButton,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: HarmonySurfaceTokens.accentTint(accent, isDark),
                borderRadius: const BorderRadius.all(
                  Radius.circular(HarmonySurfaceTokens.radiusPill),
                ),
                border: Border.all(
                  color: HarmonySurfaceTokens.accentBorder(accent, isDark),
                  width: 0.7,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 7.0,
                ),
                child: Text(
                  '继续加载更多回复',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          ColoredBox(
            color: HarmonySurfaceTokens.divider(isDark),
            child: const SizedBox(width: 24.0, height: 0.6),
          ),
          const SizedBox(width: 8.0),
          Text(
            '没有更多了',
            style: TextStyle(
              fontSize: 11.5,
              color: HarmonyTypographyTokens.muted(isDark),
            ),
          ),
          const SizedBox(width: 8.0),
          ColoredBox(
            color: HarmonySurfaceTokens.divider(isDark),
            child: const SizedBox(width: 24.0, height: 0.6),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomReplyBar({
    required bool isDark,
    required Color accent,
    required double bottomInset,
  }) {
    final rootReply = _rootReply;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: HarmonySurfaceTokens.cardBg(isDark),
        border: Border(
          top: BorderSide(
            color: HarmonySurfaceTokens.divider(isDark),
            width: 0.5,
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          14.0,
          8.0,
          14.0,
          bottomInset > 10.0 ? bottomInset : 10.0,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: HarmonyPressable(
                onTap: rootReply == null
                    ? null
                    : () => _controller.onReply(rootReply, index: -1),
                pressedScale: HarmonyMotionTokens.pressScaleSurface,
                semanticLabel: '回复主评论',
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: HarmonySurfaceTokens.insetBg(isDark),
                    borderRadius: const BorderRadius.all(
                      Radius.circular(HarmonySurfaceTokens.radiusPill),
                    ),
                    border: Border.all(
                      color: HarmonySurfaceTokens.cardBorder(isDark),
                      width: 0.6,
                    ),
                  ),
                  child: SizedBox(
                    height: 38.0,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14.0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          rootReply != null
                              ? '回复 @${HarmonyReplyTree.authorNameOf(rootReply)}'
                              : '回复这条评论',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.0,
                            color: HarmonyTypographyTokens.muted(isDark),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (rootReply != null) ...<Widget>[
              const SizedBox(width: 10.0),
              HarmonyPressable(
                onTap: () => _openShareSheet(rootReply),
                pressedScale: HarmonyMotionTokens.pressScaleButton,
                semanticLabel: '分享主评论卡片',
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: HarmonySurfaceTokens.accentTint(accent, isDark),
                    borderRadius: const BorderRadius.all(
                      Radius.circular(HarmonySurfaceTokens.radiusPill),
                    ),
                    border: Border.all(
                      color: HarmonySurfaceTokens.accentBorder(accent, isDark),
                      width: 0.7,
                    ),
                  ),
                  child: SizedBox(
                    height: 38.0,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(Icons.share_rounded, size: 15.0, color: accent),
                          const SizedBox(width: 4.0),
                          Text(
                            '分享',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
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
}
