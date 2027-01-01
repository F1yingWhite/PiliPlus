import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/models_new/msg/msg_sys/data.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

class SysMsgController
    extends CommonListController<List<MsgSysItem>?, MsgSysItem> {
  int? cursor;
  final Set<Object> _removingIds = {};

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  void handleListResponse(List<MsgSysItem> dataList) {
    if (cursor == null) {
      msgSysUpdateCursor(dataList.first.cursor);
    }
    final nextCursor = dataList.last.cursor;
    if (nextCursor == null || nextCursor == cursor) {
      isEnd = true;
    }
    cursor = nextCursor;
  }

  void msgSysUpdateCursor(int? cursor) {
    if (cursor != null) {
      MsgHttp.msgSysUpdateCursor(cursor);
    }
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    cursor = null;
    return super.onRefresh();
  }

  Future<void> onRemove(Object? id, int index) async {
    if (id == null || !_removingIds.add(id)) return;
    try {
      final res = await MsgHttp.delSysMsg(id);
      if (isClosed) return;
      if (res.isSuccess) {
        final list = loadingState.value.dataOrNull;
        if (list != null) {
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

  @override
  Future<LoadingState<List<MsgSysItem>?>> customGetData() =>
      MsgHttp.msgFeedNotify(cursor: cursor);
}
