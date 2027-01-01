import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/models_new/msg/msg_at/data.dart';
import 'package:PiliPlus/models_new/msg/msg_at/item.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

class AtMeController extends CommonListController<MsgAtData, MsgAtItem> {
  int? cursor;
  int? cursorTime;
  final Set<Object> _removingIds = {};

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  List<MsgAtItem>? getDataList(MsgAtData response) {
    final nextId = response.cursor?.id;
    final nextTime = response.cursor?.time;
    if (response.cursor?.isEnd == true ||
        (nextId == null && nextTime == null) ||
        (nextId == cursor && nextTime == cursorTime)) {
      isEnd = true;
    }
    cursor = nextId;
    cursorTime = nextTime;
    return response.items;
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    cursor = null;
    cursorTime = null;
    return super.onRefresh();
  }

  @override
  Future<LoadingState<MsgAtData>> customGetData() =>
      MsgHttp.msgFeedAtMe(cursor: cursor, cursorTime: cursorTime);

  @pragma('vm:notify-debugger-on-exception')
  Future<void> onRemove(Object? id, int index) async {
    if (id == null || !_removingIds.add(id)) return;
    try {
      final res = await MsgHttp.delMsgfeed(2, id);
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
}
