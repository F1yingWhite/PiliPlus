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

  @override
  void onInit() {
    super.onInit();
    queryDanmakuFilter();
    tabController = TabController(length: 3, vsync: this);
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }

  Future<void> queryDanmakuFilter() async {
    SmartDialog.showLoading(msg: '正在同步弹幕屏蔽规则……');
    final LoadingState<DanmakuBlockDataModel> result;
    try {
      result = await DanmakuFilterHttp.danmakuFilter();
    } finally {
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
    if (isClosed) return;
    if (result case Success(:final response)) {
      rules[0].addAll(response.rule);
      rules[1].addAll(response.rule1);
      rules[2].addAll(response.rule2);
      isLoaded = true;
      if (response.toast case final toast?) {
        SmartDialog.showToast(toast);
      }
    } else {
      result.toast();
    }
  }

  Future<bool> danmakuFilterDel(int tabIndex, int itemIndex, int id) async {
    SmartDialog.showLoading(msg: '正在删除弹幕屏蔽规则……');
    final LoadingState<void> res;
    try {
      res = await DanmakuFilterHttp.danmakuFilterDel(ids: id);
    } finally {
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
    if (isClosed) return false;
    if (res.isSuccess) {
      rules[tabIndex].removeWhere((e) => e.id == id);
      isLoaded = true;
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
    if (type == 2) {
      filter = getCrc32(ascii.encode(filter), 0).toRadixString(16);
    }
    SmartDialog.showLoading(msg: '正在添加弹幕屏蔽规则……');
    final LoadingState<SimpleRule> res;
    try {
      res = await DanmakuFilterHttp.danmakuFilterAdd(
        filter: filter,
        type: type,
      );
    } finally {
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
    if (isClosed) return false;
    if (res case Success(:final response)) {
      rules[type].add(response);
      isLoaded = true;
      SmartDialog.showToast('添加成功');
      return true;
    } else {
      res.toast();
      return false;
    }
  }
}
