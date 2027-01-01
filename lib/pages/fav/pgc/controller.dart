import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models_new/fav/fav_pgc/data.dart';
import 'package:PiliPlus/models_new/fav/fav_pgc/list.dart';
import 'package:PiliPlus/pages/common/multi_select/multi_select_controller.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FavPgcController
    extends MultiSelectController<FavPgcData, FavPgcItemModel> {
  final int type;
  final int followStatus;

  FavPgcController(this.type, this.followStatus);

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  final RxBool allSelected = false.obs;

  @override
  void handleSelect({bool checked = false, bool disableSelect = true}) {
    allSelected.value = checked;
    super.handleSelect(checked: checked, disableSelect: disableSelect);
  }

  @override
  List<FavPgcItemModel>? getDataList(FavPgcData response) {
    return response.list;
  }

  @override
  Future<LoadingState<FavPgcData>> customGetData() => FavHttp.favPgc(
    type: type,
    followStatus: followStatus,
    pn: page,
  );

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    if (enableMultiSelect.value || checkedCount != 0 || allSelected.value) {
      onDisable();
    }
    return super.onRefresh();
  }

  void onDisable() {
    handleSelect();
    rxCount.value = 0;
    enableMultiSelect.value = false;
  }

  bool _isUpdating = false;

  // 取消追番
  Future<void> pgcDel(int? seasonId) async {
    if (seasonId == null || _isUpdating) return;
    _isUpdating = true;
    try {
      final result = await VideoHttp.pgcDel(seasonId: seasonId);
      if (isClosed) return;
      if (result case Success(:final response)) {
        final list = loadingState.value.dataOrNull;
        if (list != null) {
          list.removeWhere((e) => e.seasonId == seasonId);
          loadingState.refresh();
        }
        SmartDialog.showToast(response);
      } else {
        result.toast();
      }
    } finally {
      _isUpdating = false;
    }
  }

  @override
  void onRemove() {
    assert(false, 'call onUpdateList');
  }

  Future<void> onUpdateList(int followStatus) async {
    if (_isUpdating) return;
    final removeList = allChecked.toSet();
    if (removeList.isEmpty) return;
    _isUpdating = true;
    try {
      final res = await VideoHttp.pgcUpdate(
        seasonId: removeList.map((item) => item.seasonId).join(','),
        status: followStatus,
      );
      if (isClosed) return;
      if (res case Success(:final response)) {
        try {
          final ctr = Get.find<FavPgcController>(tag: '$type$followStatus');
          if (ctr.loadingState.value case Success(:final response)) {
            final movedItems = removeList
                .map((item) => item..checked = false)
                .toList();
            if (response != null) {
              response.insertAll(0, movedItems);
              ctr.loadingState.refresh();
            } else {
              ctr.loadingState.value = Success(movedItems);
            }
            ctr.allSelected.value = false;
          }
        } catch (e) {
          if (kDebugMode) debugPrint('fav pgc onUpdate: $e');
        }
        afterDelete(removeList);
        SmartDialog.showToast(response);
      } else {
        res.toast();
      }
    } finally {
      _isUpdating = false;
    }
  }

  Future<void> onUpdate(int followStatus, int? seasonId) async {
    if (seasonId == null || _isUpdating) return;
    _isUpdating = true;
    try {
      final res = await VideoHttp.pgcUpdate(
        seasonId: seasonId.toString(),
        status: followStatus,
      );
      if (isClosed) return;
      if (res case Success(:final response)) {
        final list = loadingState.value.dataOrNull;
        if (list == null) return;
        final index = list.indexWhere((e) => e.seasonId == seasonId);
        if (index == -1) return;
        final item = list.removeAt(index);
        loadingState.refresh();
        try {
          final ctr = Get.find<FavPgcController>(tag: '$type$followStatus');
          if (ctr.loadingState.value case Success(:final response)) {
            if (response != null) {
              response.insert(0, item);
              ctr.loadingState.refresh();
            } else {
              ctr.loadingState.value = Success([item]);
            }
            ctr.allSelected.value = false;
          }
        } catch (e) {
          if (kDebugMode) debugPrint('fav pgc pgcUpdate: $e');
        }
        SmartDialog.showToast(response);
      } else {
        res.toast();
      }
    } finally {
      _isUpdating = false;
    }
  }
}
