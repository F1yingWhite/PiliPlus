import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/models_new/msg/msg_like/data.dart';
import 'package:PiliPlus/models_new/msg/msg_like/item.dart';
import 'package:PiliPlus/pages/common/common_data_controller.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

class LikeMeController
    extends
        CommonDataController<
          MsgLikeData,
          Pair<List<MsgLikeItem>, List<MsgLikeItem>>
        > {
  int? cursor;
  int? cursorTime;

  bool isEnd = false;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (!isRefresh && isEnd) {
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<MsgLikeData> response) {
    MsgLikeData data = response.response;
    final nextId = data.total?.cursor?.id;
    final nextTime = data.total?.cursor?.time;
    if (data.total?.cursor?.isEnd == true ||
        data.total?.items.isNullOrEmpty == true ||
        (nextId == null && nextTime == null) ||
        (!isRefresh && nextId == cursor && nextTime == cursorTime)) {
      isEnd = true;
    }
    cursor = nextId;
    cursorTime = nextTime;
    List<MsgLikeItem> latest = data.latest?.items ?? <MsgLikeItem>[];
    List<MsgLikeItem> total = data.total?.items ?? <MsgLikeItem>[];
    if (!isRefresh) {
      if (loadingState.value case Success(:final response)) {
        latest = response.first;
        total.insertAll(0, response.second);
      }
    }
    loadingState.value = Success(Pair(first: latest, second: total));
    return true;
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    cursor = null;
    cursorTime = null;
    isEnd = false;
    return super.onRefresh();
  }

  @override
  Future<LoadingState<MsgLikeData>> customGetData() =>
      MsgHttp.msgFeedLikeMe(cursor: cursor, cursorTime: cursorTime);

  final Set<Object> _removingIds = {};

  Future<void> onRemove(dynamic id, int index, bool isLatest) async {
    if (id == null || !_removingIds.add(id)) return;
    try {
      final res = await MsgHttp.delMsgfeed(0, id);
      if (isClosed) return;
      if (res.isSuccess) {
        if (loadingState.value case Success(:final response)) {
          final list = isLatest ? response.first : response.second;
          final targetIndex =
              index >= 0 && index < list.length && list[index].id == id
              ? index
              : list.indexWhere((e) => e.id == id);
          if (targetIndex != -1) {
            list.removeAt(targetIndex);
            loadingState.refresh();
          }
        }
        SmartDialog.showToast('删除成功');
      } else {
        res.toast();
      }
    } catch (_) {
    } finally {
      _removingIds.remove(id);
    }
  }

  final Set<dynamic> _updatingNoticeIds = {};

  Future<void> onSetNotice(MsgLikeItem item, bool isNotice) async {
    final id = item.id;
    if (id == null || !_updatingNoticeIds.add(id)) return;
    try {
      int noticeState = isNotice ? 1 : 0;
      final res = await MsgHttp.msgSetNotice(
        id: id,
        noticeState: noticeState,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        item.noticeState = noticeState;
        loadingState.refresh();
        SmartDialog.showToast('设置成功');
      } else {
        res.toast();
      }
    } finally {
      _updatingNoticeIds.remove(id);
    }
  }
}
