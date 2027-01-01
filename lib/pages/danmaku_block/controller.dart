import 'dart:convert';

import 'package:PiliPlus/http/danmaku_block.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/dm_block_type.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';
import 'package:archive/archive.dart' show getCrc32;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DanmakuBlockController extends GetxController
    with GetSingleTickerProviderStateMixin {
  late final List<RxList<SimpleRule>> rules = List.generate(
    DmBlockType.values.length,
    (_) => <SimpleRule>[].obs,
  );

  late TabController tabController;
  bool isLoaded = false;
  bool _isQuerying = false;
  bool _isAdding = false;
  final Set<int> _deletingIds = {};
  final RxBool hasError = false.obs;
  final RxnString errorMsg = RxnString();

  @override
  void onInit() {
    super.onInit();
    queryDanmakuFilter();
    tabController = TabController(
      length: DmBlockType.values.length,
      vsync: this,
    );
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }

  Future<void> queryDanmakuFilter() async {
    if (_isQuerying) return;
    _isQuerying = true;
    SmartDialog.showLoading(msg: '正在同步弹幕屏蔽规则……');
    final LoadingState<DanmakuBlockDataModel> result;
    try {
      result = await DanmakuFilterHttp.danmakuFilter();
    } finally {
      _isQuerying = false;
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
    if (isClosed) return;
    if (result case Success(:final response)) {
      rules[0].assignAll(response.rule);
      rules[1].assignAll(response.rule1);
      rules[2].assignAll(response.rule2);
      isLoaded = true;
      hasError.value = false;
      errorMsg.value = null;
      if (response.toast case final toast?) {
        SmartDialog.showToast(toast);
      }
    } else {
      if (!isLoaded) {
        hasError.value = true;
        errorMsg.value = result.toString();
      }
      result.toast();
    }
  }

  Future<bool> danmakuFilterDel(int tabIndex, int itemIndex, int id) async {
    if (!_deletingIds.add(id)) return false;
    SmartDialog.showLoading(msg: '正在删除弹幕屏蔽规则……');
    final LoadingState<void> res;
    try {
      res = await DanmakuFilterHttp.danmakuFilterDel(ids: id);
    } finally {
      _deletingIds.remove(id);
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
    if (isClosed) return false;
    if (res.isSuccess) {
      rules[tabIndex].removeWhere((e) => e.id == id);
      SmartDialog.showToast('删除成功');
      return true;
    } else {
      res.toast();
      return false;
    }
  }

  Future<bool> danmakuFilterAdd({
    required String filter,
    required int type,
  }) async {
    if (_isAdding) return false;
    filter = filter.trim();
    if (filter.isEmpty) {
      SmartDialog.showToast('输入内容不能为空');
      return false;
    }
    if (type == 2) {
      if (!RegExp(r'^\d+$').hasMatch(filter)) {
        SmartDialog.showToast('请输入有效的用户UID');
        return false;
      }
      filter = getCrc32(ascii.encode(filter), 0).toRadixString(16);
    }
    _isAdding = true;
    SmartDialog.showLoading(msg: '正在添加弹幕屏蔽规则……');
    final LoadingState<SimpleRule> res;
    try {
      res = await DanmakuFilterHttp.danmakuFilterAdd(
        filter: filter,
        type: type,
      );
    } finally {
      _isAdding = false;
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
    if (isClosed) return false;
    if (res case Success(:final response)) {
      rules[type].add(response);
      SmartDialog.showToast('添加成功');
      return true;
    } else {
      res.toast();
      return false;
    }
  }
}
