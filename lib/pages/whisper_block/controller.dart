import 'package:PiliPlus/grpc/bilibili/app/im/v1.pb.dart';
import 'package:PiliPlus/grpc/im.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class WhisperBlockController
    extends
        CommonListController<KeywordBlockingListReply, KeywordBlockingItem> {
  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  RxInt count = 0.obs;
  int? listLimit;
  int? charLimit;

  @override
  List<KeywordBlockingItem>? getDataList(KeywordBlockingListReply response) {
    count.value = response.items.length;
    listLimit = response.listLimit;
    charLimit = response.charLimit;
    return response.items;
  }

  @override
  Future<LoadingState<KeywordBlockingListReply>> customGetData() =>
      ImGrpc.keywordBlockingList();

  bool _isAdding = false;

  Future<bool> onAdd(String keyword) async {
    if (_isAdding) return false;
    _isAdding = true;
    try {
      final res = await ImGrpc.keywordBlockingAdd(keyword);
      if (isClosed) return false;
      if (res.isSuccess) {
        final list = loadingState.value.dataOrNull;
        if (list != null) {
          list.add(KeywordBlockingItem(keyword: keyword));
          loadingState.refresh();
          count.value = list.length;
        } else {
          count.value += 1;
        }
        SmartDialog.showToast('添加成功');
        return true;
      } else {
        res.toast();
        return false;
      }
    } finally {
      _isAdding = false;
    }
  }

  Future<void> onRemove(KeywordBlockingItem item) async {
    final res = await ImGrpc.keywordBlockingDelete(item.keyword);
    if (isClosed) return;
    if (res.isSuccess) {
      final list = loadingState.value.dataOrNull;
      if (list != null) {
        list.remove(item);
        loadingState.refresh();
        count.value = list.length;
      } else if (count.value > 0) {
        count.value -= 1;
      }
      SmartDialog.showToast('删除成功');
    } else {
      res.toast();
    }
  }
}
