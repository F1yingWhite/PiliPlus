import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/models_new/sub/sub/data.dart';
import 'package:PiliPlus/models_new/sub/sub/list.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SubController extends CommonListController<SubData, SubItemModel> {
  late final account = Accounts.main;
  final Set<int> _cancelingIds = {};

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (!account.isLogin) {
      loadingState.value = const Error('账号未登录');
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  // 取消订阅
  void cancelSub(SubItemModel subFolderItem) {
    final context = Get.context;
    if (context == null || !context.mounted) return;
    final id = subFolderItem.id;
    final type = subFolderItem.type;
    if (id == null || type == null) return;
    if (_cancelingIds.contains(id)) return;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('提示'),
        content: const Text('确定取消订阅吗？'),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(
                color: Theme.of(dialogContext).colorScheme.outline,
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              Get.back();
              if (!_cancelingIds.add(id)) return;
              try {
                final res = await FavHttp.cancelSub(
                  id: id,
                  type: type,
                );
                if (isClosed) return;
                if (res.isSuccess) {
                  if (loadingState.value.dataOrNull?.remove(subFolderItem) ??
                      false) {
                    loadingState.refresh();
                  }
                  SmartDialog.showToast('取消订阅成功');
                } else {
                  res.toast();
                }
              } finally {
                _cancelingIds.remove(id);
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @override
  List<SubItemModel>? getDataList(SubData response) {
    if (response.hasMore == false) {
      isEnd = true;
    }
    return response.list;
  }

  @override
  Future<LoadingState<SubData>> customGetData() => UserHttp.userSubFolder(
    pn: page,
    ps: 20,
    mid: account.mid,
  );
}
