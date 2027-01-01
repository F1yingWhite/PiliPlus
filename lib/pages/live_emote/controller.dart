import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_emote/datum.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LiveEmotePanelController
    extends CommonListController<List<LiveEmoteDatum>?, LiveEmoteDatum>
    with GetTickerProviderStateMixin {
  LiveEmotePanelController(this.roomId);
  final int roomId;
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
    queryData();
  }

  @override
  bool customHandleResponse(
    bool isRefresh,
    Success<List<LiveEmoteDatum>?> response,
  ) {
    if (isClosed) return true;
    _scheduleDisposeTabController(tabController);
    tabController = null;
    if (response.response?.isNotEmpty == true) {
      tabController = TabController(
        length: response.response!.length,
        vsync: this,
      );
    }
    loadingState.value = response;
    return true;
  }

  @override
  Future<LoadingState<List<LiveEmoteDatum>?>> customGetData() =>
      LiveHttp.getLiveEmoticons(roomId: roomId);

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
