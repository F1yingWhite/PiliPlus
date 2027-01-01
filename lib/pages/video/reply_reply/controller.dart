import 'dart:async';
import 'dart:collection';

import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, DetailListReply;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_mention/item.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:PiliPlus/pages/common/reply/reply_controller.dart';
import 'package:PiliPlus/pages/video/reply_new/view.dart';
import 'package:PiliPlus/pages/video/reply_reply/tree.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class VideoReplyReplyController extends ReplyController
    with
        GetSingleTickerProviderStateMixin,
        ReplyLocateMixin,
        BaseReplyFoldMixin,
        CommonReloadMixin {
  VideoReplyReplyController({
    required this.hasRoot,
    required this.id,
    required this.oid,
    required this.rpid,
    required this.dialog,
    required this.replyType,
  });
  final int? dialog;
  int? id;
  // 视频aid 请求时使用的oid
  @override
  int oid;
  // rpid 请求楼中楼回复
  int rpid;
  @override
  int replyType;

  bool hasRoot = false;
  final firstFloor = Rxn<ReplyInfo>();

  final index = RxnInt();

  final listController = ListController();

  late final horizontalPreview = Pref.horizontalPreview;

  @override
  dynamic get sourceId => replyType == 1 ? IdUtils.av2bv(oid) : oid;

  @override
  ReplySortType get prefSortType => Pref.reply2SortType;

  late final removedReply = HashMap<Int64, ReplyInfo>();

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  List<ReplyInfo>? getDataList(response) {
    return dialog != null ? response.replies : response.root.replies;
  }

  @override
  bool customHandleResponse(bool isRefresh, Success response) {
    final data = response.response;

    if (isRefresh) {
      handleSubjectControl(data.subjectControl);
    }

    // reply2Reply // isDialogue.not
    if (data is DetailListReply) {
      count.value = data.root.count.toInt();
      if (isRefresh && !hasRoot) {
        firstFloor.value ??= data.root;
      }
      if (id != null) {
        setIndexById(Int64(id!), data.root.replies);
        id = null;
      }

      getFoldCard(data.mixedCards);
    }

    handlePagination(
      cursor: data.cursor,
      offset: data.paginationReply.nextOffset,
    );

    return false;
  }

  Iterable<ReplyInfo> getParentChain(int index, ReplyInfo? firstFloor) {
    final data = loadingState.value.dataOrNull;
    if (data == null || index < 0 || index >= data.length) {
      return const Iterable.empty();
    }
    final item = data[index];
    final replies = [item];
    for (var i = index - 1, parent = item.parent; i >= 0; i--) {
      final item = data[i];
      if (item.id == parent) {
        replies.add(item);
        parent = item.parent;
      }
    }
    if (firstFloor != null && firstFloor.id != replies.last.id) {
      replies.add(firstFloor);
    }
    return replies.reversed;
  }

  bool setIndexById(Int64 id64, [List<ReplyInfo>? replies]) {
    final list = replies ?? loadingState.value.dataOrNull;
    if (list == null || list.isEmpty) return false;
    final index = list.indexWhere(
      (item) => item.id == id64,
    );
    if (index != -1) {
      this.index.value = index;
      jumpToItem(index);
      return true;
    }
    return false;
  }

  ExtendedNestedScrollController? nestedController;

  @pragma('vm:notify-debugger-on-exception')
  void jumpToItem(int index) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (isClosed) return;
      colorAnimController.forward(from: 0);
      try {
        // ignore: invalid_use_of_visible_for_testing_member
        final offset = listController.getOffsetToReveal(index, 0.25);
        if (offset.isFinite) {
          if (nestedController case final nestedController?) {
            nestedController.nestedPositions.last.localJumpTo(offset);
          } else {
            scrollController.jumpTo(offset);
          }
        }
      } catch (_) {}
    });
  }

  @override
  Future<LoadingState> customGetData() => dialog != null
      ? ReplyGrpc.dialogList(
          type: replyType,
          oid: oid,
          root: rpid,
          dialog: dialog!,
          offset: nextOffset,
        )
      : ReplyGrpc.detailList(
          type: replyType,
          oid: oid,
          root: rpid,
          rpid: id ?? 0,
          mode: mode,
          offset: nextOffset,
          removed: removedReply,
        );

  @override
  Future<void> onReload() {
    _cancelReplyTimer();
    _inflightReply = null;
    showReplyTree = false;
    replyTree.value = null;
    progress.value = 0;
    removedReply.clear();
    if (loadingState.value.isSuccess) {
      index.value = null;
    }
    return super.onReload();
  }

  Future<ReplyInfo?> _sendReply(ReplyInfo replyItem) async {
    final (bool inputDisable, String? hint) = replyHint;
    if (inputDisable) return null;

    final oid = replyItem.oid.toInt();
    final rootId = replyItem.root == Int64.ZERO
        ? replyItem.id.toInt()
        : replyItem.root.toInt();
    final parentId = replyItem.id.toInt();
    final key = oid + parentId;

    final replyInfo = await Get.key.currentState!.push(
      PublishRoute<ReplyInfo>(
        pageBuilder: (context, _, _) {
          return ReplyPage(
            hint: hint,
            oid: oid,
            root: rootId,
            parent: parentId,
            replyType: replyType,
            replyItem: replyItem,
            items: savedReplies[key],
            onSave: (reply) {
              if (reply.isEmpty) {
                savedReplies.remove(key);
              } else {
                savedReplies[key] = reply.toList();
              }
            },
          );
        },
      ),
    );

    if (isClosed) return null;
    if (replyInfo != null) {
      savedReplies.remove(key);
      count.value += 1;
      if (enableCommAntifraud) {
        onCheckReply(replyInfo, isManual: false);
      }
    }
    return replyInfo;
  }

  @override
  Future<void> onReply(
    covariant ReplyInfo replyItem, {
    int? oid,
    int? replyType,
    covariant int index = -1,
    MentionItem? mentionItem,
  }) async {
    assert(
      index != -1 ||
          replyItem.root == Int64.ZERO ||
          replyItem.root == replyItem.id,
    );

    final replyInfo = await _sendReply(replyItem);
    if (isClosed) return;
    if (replyInfo != null) {
      final data = loadingState.value.dataOrNull;
      if (data != null) {
        final insertIndex = (index + 1).clamp(0, data.length);
        data.insert(insertIndex, replyInfo);
        loadingState.refresh();
      }
      if (showReplyTree) {
        buildTree();
      }
    }
  }

  Timer? _replyTimer;
  Future<void>? _inflightReply;
  int _fetchGen = 0;
  final progress = RxDouble(0);

  bool get inFetchReply => _replyTimer != null || _inflightReply != null;

  void _cancelReplyTimer() {
    _fetchGen++;
    _replyTimer?.cancel();
    _replyTimer = null;
  }

  void nextReplyRound() {
    if (isClosed || _inflightReply != null) return;
    _cancelReplyTimer();
    _inflightReply = _fetchNextReply();
  }

  void _createReplyTimer() {
    _replyTimer = Timer(const Duration(milliseconds: 300), nextReplyRound);
  }

  Future<void> _fetchNextReply() async {
    final gen = _fetchGen;
    final prevPage = page;
    final prevOffset = nextOffset;
    final hadFoldCard = foldCard != null;
    final wasEnd = isEnd;
    try {
      if (isEnd && hadFoldCard) {
        await loadFoldList(toast: false);
      } else {
        await queryData(false);
      }
    } finally {
      if (gen == _fetchGen) {
        _inflightReply = null;
      }
    }
    if (!isClosed && gen == _fetchGen) {
      if (isEnd && foldCard == null) {
        buildTree();
      } else {
        final madeProgress =
            page != prevPage ||
            nextOffset != prevOffset ||
            (hadFoldCard && foldCard == null) ||
            (!wasEnd && isEnd);
        if (loadingState.rawValue.isSuccess && madeProgress) {
          _createReplyTimer();
        }
      }
    }
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    await super.queryData(isRefresh);
    if (isClosed) return;
    if (isEnd) {
      progress.value = 1.0;
    } else if (count.rawValue > 0) {
      progress.value =
          ((loadingState.rawValue.dataOrNull?.length ?? 0) / count.rawValue)
              .clamp(0.0, 1.0);
    }
  }

  @override
  Future<void> onLoadMore() {
    if (_replyTimer != null) {
      assert(_inflightReply == null);
      _cancelReplyTimer();
      return _inflightReply = _fetchNextReply();
    } else if (_inflightReply case final future?) {
      return future;
    }
    return super.onLoadMore();
  }

  @override
  void queryBySort() {
    if (showReplyTree || sortType.value == ReplySortType.select) return;
    final wasFetching = inFetchReply;
    _cancelReplyTimer();
    if (wasFetching) {
      _inflightReply = null;
      isLoading = false;
    }
    super.queryBySort();
  }

  @override
  Future<void> onRefresh() async {
    final inflight = _inflightReply;
    _cancelReplyTimer();
    _inflightReply = null;
    if (inflight != null) {
      await inflight;
      if (isClosed) return;
    }
    showReplyTree = false;
    replyTree.value = null;
    progress.value = 0;
    removedReply.clear();
    return super.onRefresh();
  }

  @override
  void onClose() {
    _cancelReplyTimer();
    _inflightReply = null;
    listController.dispose();
    super.onClose();
  }

  bool showReplyTree = false;
  final replyTree = Rxn<ReplyTree>();

  void buildTree() {
    final data = loadingState.rawValue.dataOrNull;
    if (data == null || data.isEmpty) return;
    final seen = HashSet<Int64>();
    data.retainWhere((i) => seen.add(i.id));
    showReplyTree = true;
    replyTree.value = ReplyTree.build(
      data: data,
      seen: seen,
      rootId: firstFloor.rawValue?.id ?? data.first.root,
      removed: removedReply,
      foldDepth: Pref.foldDepth,
    );
  }

  void toggleCollapseTree(int index) {
    replyTree
      ..rawValue!.toggleCollapse(index)
      ..refresh();
  }

  bool setIndexByTreeNode(int end, ReplyTreeNode? node) {
    if (node != null) {
      final index = replyTree.rawValue!.reverseIdentityIndexOf(node, end);
      if (index != -1) {
        this.index.value = index;
        jumpToItem(index);
        return true;
      }
    }
    return false;
  }

  int _findTreeNodeIndex(ReplyTree tree, ReplyInfo replyItem) {
    for (int i = 0; i < tree.length; i++) {
      if (identical(tree[i].reply, replyItem)) {
        return i;
      }
    }
    return -1;
  }

  Future<void> onReplyByTreeNode(int index, ReplyInfo replyItem) async {
    final replyInfo = await _sendReply(replyItem);
    if (isClosed) return;
    if (replyInfo != null) {
      final tree = replyTree.rawValue;
      if (tree != null) {
        final idx = _findTreeNodeIndex(tree, replyItem);
        if (idx != -1) {
          tree.appendLeaf(replyInfo, idx);
          replyTree.refresh();
        }
      }

      final data = loadingState.rawValue.dataOrNull;
      if (data != null) {
        final dataIdx = data.reverseIdentityIndexOf(replyItem);
        if (dataIdx != -1) {
          data.insert(dataIdx + 1, replyInfo);
        } else {
          data.add(replyInfo);
        }
      }
    }
  }

  void onRemoveByTreeNode(int index, ReplyInfo replyItem) {
    final tree = replyTree.rawValue;
    if (tree != null) {
      final idx = _findTreeNodeIndex(tree, replyItem);
      if (idx != -1) {
        tree.remove(idx);
        replyTree.refresh();
      }
    }

    final data = loadingState.rawValue.dataOrNull;
    if (data != null) {
      final dataIdx = data.reverseIdentityIndexOf(replyItem);
      if (dataIdx != -1) {
        onRemove(dataIdx, replyItem, null);
      }
    }
  }
}
