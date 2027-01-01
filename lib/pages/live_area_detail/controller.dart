import 'dart:math';

import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_area_list/area_item.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:get/get_state_manager/src/rx_flutter/rx_ticket_provider_mixin.dart';
import 'package:material_ui/material_ui.dart' show TabController, WidgetsBinding;

class LiveAreaDetailController
    extends CommonListController<List<AreaItem>?, AreaItem>
    with GetTickerProviderStateMixin {
  LiveAreaDetailController(this.areaId, this.parentAreaId);
  final dynamic areaId;
  final dynamic parentAreaId;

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

  bool showFirstFrame = false;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  List<AreaItem>? getDataList(List<AreaItem>? response) {
    if (isClosed) return response;
    _scheduleDisposeTabController(tabController);
    tabController = null;
    if (response != null && response.isNotEmpty) {
      final initialIndex = areaId == null
          ? 0
          : max(
              0,
              response.indexWhere((e) => e.id?.toString() == areaId.toString()),
            );
      tabController = TabController(
        length: response.length,
        initialIndex: initialIndex,
        vsync: this,
      );
    }
    return response;
  }

  @override
  Future<LoadingState<List<AreaItem>?>> customGetData() {
    final Object? parentId = parentAreaId;
    if (parentId == null) {
      return Future.syncValue(const Success(null));
    }
    return LiveHttp.liveRoomAreaList(parentid: parentId);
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
