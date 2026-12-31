import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/models_new/history/data.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/common/search/common_search_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:flutter/widgets.dart' show Text;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class HistorySearchController
    extends CommonSearchController<HistoryData, HistoryItemModel>
    with CommonMultiSelectMixin<HistoryItemModel>, DeleteItemMixin {
  @override
  Future<LoadingState<HistoryData>> customGetData() => UserHttp.searchHistory(
    pn: page,
    keyword: editController.value.text,
    account: account,
  );

  @override
  List<HistoryItemModel>? getDataList(HistoryData response) {
    return response.list;
  }

  final account = Accounts.history;
  final Set<String> _deletingKeys = {};
  bool _isRemoving = false;

  Future<void> onDelHistory(int index, kid, String business) async {
    final key = '${business}_$kid';
    if (!_deletingKeys.add(key)) return;
    try {
      final res = await UserHttp.delHistory(
        key,
        account: account,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        final list = loadingState.value.dataOrNull;
        if (list != null) {
          if (index >= 0 &&
              index < list.length &&
              list[index].kid == kid &&
              list[index].history.business == business) {
            list.removeAt(index);
          } else {
            list.removeWhere(
              (item) => item.kid == kid && item.history.business == business,
            );
          }
          loadingState.refresh();
        }
        SmartDialog.showToast('已删除');
      } else {
        res.toast();
      }
    } finally {
      _deletingKeys.remove(key);
    }
  }

  @override
  void onRemove() {
    final context = Get.context;
    if (context == null || _isRemoving) return;
    showConfirmDialog(
      context: context,
      title: const Text('提示'),
      content: const Text('确认删除所选历史记录吗？'),
      onConfirm: () async {
        if (_isRemoving) return;
        final removeList = allChecked
            .where((item) => item.history.business != null && item.kid != null)
            .toSet();
        if (removeList.isEmpty) return;
        _isRemoving = true;
        SmartDialog.showLoading(msg: '请求中');
        try {
          final response = await UserHttp.delHistory(
            removeList
                .map((item) => '${item.history.business!}_${item.kid!}')
                .join(','),
            account: account,
          );
          if (isClosed) return;
          if (response.isSuccess) {
            afterDelete(removeList);
            SmartDialog.showToast('已删除');
          } else {
            response.toast();
          }
        } finally {
          _isRemoving = false;
          SmartDialog.dismiss(status: SmartStatus.loading);
        }
      },
    );
  }
}
