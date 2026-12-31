import 'dart:async';

import 'package:PiliPlus/models/common/rank_type.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/rank/zone/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class RankController extends GetxController
    with GetSingleTickerProviderStateMixin, ScrollOrRefreshMixin {
  RxInt tabIndex = 0.obs;
  late TabController tabController;

  ZoneController? get controllerOrNull {
    final index = tabController.index;
    if (index < 0 || index >= RankType.values.length) {
      return null;
    }
    final item = RankType.values[index];
    final tag = '${item.rid}${item.seasonType}';
    return Get.isRegistered<ZoneController>(tag: tag)
        ? Get.find<ZoneController>(tag: tag)
        : null;
  }

  ZoneController get controller {
    final item = RankType.values[tabController.index];
    return Get.find<ZoneController>(tag: '${item.rid}${item.seasonType}');
  }

  @override
  ScrollController get scrollController => controller.scrollController;

  @override
  void onInit() {
    super.onInit();
    tabController = TabController(length: RankType.values.length, vsync: this);
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }

  @override
  void animateToTop() => controllerOrNull?.animateToTop();

  @override
  void toTopOrRefresh() => controllerOrNull?.toTopOrRefresh();

  @override
  Future<void> onRefresh() =>
      controllerOrNull?.onRefresh() ?? Future.syncValue(null);

  @override
  Future<void> showRefresh() =>
      controllerOrNull?.showRefresh() ?? Future.syncValue(null);
}
