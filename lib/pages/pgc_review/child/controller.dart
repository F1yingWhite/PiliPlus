import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/pgc.dart';
import 'package:PiliPlus/models/common/pgc_review_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_review/data.dart';
import 'package:PiliPlus/models_new/pgc/pgc_review/list.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class PgcReviewController
    extends CommonListController<PgcReviewData, PgcReviewItemModel>
    with CommonReloadMixin {
  PgcReviewController({required this.type, required this.mediaId});

  final PgcReviewType type;
  final dynamic mediaId;

  final count = RxnInt();
  String? next;
  final sortType = PgcReviewSortType.def.obs;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    next = null;
    return super.onRefresh();
  }

  @override
  void checkIsEnd(int length) {
    final count = this.count.value;
    if (count != null && length >= count) {
      isEnd = true;
    }
  }

  @override
  List<PgcReviewItemModel>? getDataList(PgcReviewData response) {
    if (type == PgcReviewType.long &&
        sortType.value == PgcReviewSortType.latest) {
      count.value = null;
    } else {
      count.value = response.count;
    }
    final nextCursor = response.next;
    if (nextCursor == null || nextCursor.isEmpty || nextCursor == next) {
      isEnd = true;
    }
    next = nextCursor;

    return response.list;
  }

  @override
  Future<LoadingState<PgcReviewData>> customGetData() => PgcHttp.pgcReview(
    type: type,
    mediaId: mediaId,
    next: next,
    sort: sortType.value.sort,
  );

  final Set<int> _pendingVotes = {};

  Future<void> onLike(
    PgcReviewItemModel item,
    bool isLike,
    int? reviewId,
  ) async {
    if (reviewId == null || mediaId == null) return;
    if (!_pendingVotes.add(reviewId)) return;
    try {
      final res = await PgcHttp.pgcReviewLike(
        mediaId: mediaId,
        reviewId: reviewId,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        int likes = item.stat?.likes ?? 0;
        item.stat
          ?..liked = isLike ? 0 : 1
          ..likes = isLike ? likes - 1 : likes + 1;
        if (!isLike) {
          item.stat?.disliked = 0;
        }
        loadingState.refresh();
      } else {
        res.toast();
      }
    } finally {
      _pendingVotes.remove(reviewId);
    }
  }

  Future<void> onDislike(
    PgcReviewItemModel item,
    bool isDislike,
    int? reviewId,
  ) async {
    if (reviewId == null || mediaId == null) return;
    if (!_pendingVotes.add(reviewId)) return;
    try {
      final res = await PgcHttp.pgcReviewDislike(
        mediaId: mediaId,
        reviewId: reviewId,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        item.stat?.disliked = isDislike ? 0 : 1;
        if (!isDislike) {
          if (item.stat?.liked == 1) {
            item.stat?.likes = (item.stat?.likes ?? 1) - 1;
          }
          item.stat?.liked = 0;
        }
        loadingState.refresh();
      } else {
        res.toast();
      }
    } finally {
      _pendingVotes.remove(reviewId);
    }
  }

  final Set<int> _pendingDeletes = {};

  Future<void> onDel(int reviewId) async {
    if (mediaId == null) return;
    if (!_pendingDeletes.add(reviewId)) return;
    try {
      final res = await PgcHttp.pgcReviewDel(
        mediaId: mediaId,
        reviewId: reviewId,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        final list = loadingState.value.dataOrNull;
        if (list != null) {
          final prevLen = list.length;
          list.removeWhere((e) => e.reviewId == reviewId);
          if (list.length != prevLen) {
            loadingState.refresh();
          }
        }
        SmartDialog.showToast('删除成功');
      } else {
        res.toast();
      }
    } finally {
      _pendingDeletes.remove(reviewId);
    }
  }

  void queryBySort() {
    if (isLoading) return;
    sortType.value = sortType.value == PgcReviewSortType.def
        ? PgcReviewSortType.latest
        : PgcReviewSortType.def;
    onReload();
  }
}
