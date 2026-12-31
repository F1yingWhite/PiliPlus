import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

class MemberDynamicsController
    extends CommonListController<DynamicsDataModel, DynamicItemModel> {
  MemberDynamicsController(this.mid);
  int mid;
  String offset = '';

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> onRefresh() {
    offset = '';
    return super.onRefresh();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (!isRefresh && (isEnd || offset == '-1')) {
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  @override
  List<DynamicItemModel>? getDataList(DynamicsDataModel response) {
    offset = response.offset?.isNotEmpty == true ? response.offset! : '-1';
    if (response.hasMore == false) {
      isEnd = true;
    }
    return response.items;
  }

  @override
  Future<LoadingState<DynamicsDataModel>> customGetData() =>
      MemberHttp.memberDynamic(
        offset: offset,
        mid: mid,
      );

  Future<void> onRemove(dynamic dynamicId) async {
    final res = await MsgHttp.removeDynamic(dynIdStr: dynamicId);
    if (isClosed) return;
    if (res.isSuccess) {
      if (loadingState.value case Success(response: final list?)) {
        list.removeWhere((item) => item.idStr == dynamicId);
        loadingState.refresh();
      }
      SmartDialog.showToast('删除成功');
    } else {
      res.toast();
    }
  }

  Future<void> onSetTop(bool isTop, Object dynamicId) async {
    final res = await (isTop
        ? DynamicsHttp.rmTop(dynamicId: dynamicId)
        : DynamicsHttp.setTop(dynamicId: dynamicId));
    if (isClosed) return;
    if (res.isSuccess) {
      if (loadingState.value case Success(response: final list?)
          when list.isNotEmpty) {
        if (isTop) {
          list[0].modules
            ..moduleTag = null
            ..moduleAuthor?.isTop = false;
          loadingState.refresh();
        } else {
          final idx = list.indexWhere((item) => item.idStr == dynamicId);
          if (idx != -1) {
            list[0].modules
              ..moduleTag = null
              ..moduleAuthor?.isTop = false;
            final item = list.removeAt(idx);
            item.modules
              ..moduleTag = ModuleTag(text: '置顶')
              ..moduleAuthor?.isTop = true;
            list.insert(0, item);
            loadingState.refresh();
          }
        }
      }
      SmartDialog.showToast(isTop ? '取消置顶成功' : '置顶成功');
    } else {
      res.toast();
    }
  }
}
