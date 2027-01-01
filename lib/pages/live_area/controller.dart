import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_area_list/area_item.dart';
import 'package:PiliPlus/models_new/live/live_area_list/area_list.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' show TabController, WidgetsBinding;

class LiveAreaController extends CommonListController<List<AreaList>?, AreaList>
    with GetTickerProviderStateMixin {
  late final isLogin = Accounts.main.isLogin;

  late final isEditing = false.obs;
  late final favInfo = {};
  bool _isSavingFav = false;

  TabController? tabController;
  final List<TabController> _pendingDisposeTabControllers = [];

  void _scheduleDisposeTabController(TabController? ctr) {
    if (ctr == null) return;
    _pendingDisposeTabControllers.add(ctr);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pendingDisposeTabControllers.remove(ctr)) {
        ctr.dispose();
      }
    });
  }

  @override
  void onInit() {
    super.onInit();
    if (isLogin) {
      queryFavTags();
    }
    queryData();
  }

  @override
  Future<void> onRefresh() {
    if (isLogin) {
      queryFavTags();
    }
    return super.onRefresh();
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<List<AreaList>?> response) {
    if (isClosed) return true;
    _scheduleDisposeTabController(tabController);
    tabController = null;
    final length = response.response?.length;
    if (length != null && length != 0) {
      tabController = TabController(length: length, vsync: this);
    }
    return super.customHandleResponse(isRefresh, response);
  }

  Rx<LoadingState<List<AreaItem>>> favState =
      LoadingState<List<AreaItem>>.loading().obs;

  @override
  Future<LoadingState<List<AreaList>?>> customGetData() =>
      LiveHttp.liveAreaList();

  Future<void> queryFavTags() async {
    final res = await LiveHttp.getLiveFavTag();
    if (isClosed) return;
    favState.value = res;
  }

  Future<void> setFavTag() async {
    if (_isSavingFav) return;
    if (favState.value case Success(:final response)) {
      _isSavingFav = true;
      try {
        final res = await LiveHttp.setLiveFavTag(
          ids: response.map((e) => e.id).join(','),
        );
        if (isClosed) return;
        if (res.isSuccess) {
          isEditing.value = false;
          SmartDialog.showToast('设置成功');
        } else {
          res.toast();
        }
      } finally {
        _isSavingFav = false;
      }
    } else {
      isEditing.value = false;
    }
  }

  void onEdit() {
    if (isEditing.value) {
      setFavTag();
    } else {
      isEditing.toggle();
    }
  }

  @override
  void onClose() {
    for (final ctr in _pendingDisposeTabControllers) {
      ctr.dispose();
    }
    _pendingDisposeTabControllers.clear();
    tabController?.dispose();
    tabController = null;
    super.onClose();
  }
}
