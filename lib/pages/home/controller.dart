import 'dart:async';
import 'dart:math';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:dio/dio.dart' show Options;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class HomeController extends GetxController
    with GetSingleTickerProviderStateMixin, ScrollOrRefreshMixin {
  late List<HomeTabType> tabs;
  late TabController tabController;

  RxBool? showTopBar;
  late final bool hideTopBar;

  bool enableSearchWord = Pref.enableSearchWord;
  late final RxString defaultSearch = ''.obs;
  late int lateCheckSearchAt = 0;

  ScrollOrRefreshMixin? get controllerOrNull {
    final idx = tabController.index;
    if (idx < 0 || idx >= tabs.length) return null;
    return tabs[idx].ctrOrNull;
  }

  ScrollOrRefreshMixin get controller => tabs[tabController.index].ctr();

  @override
  ScrollController get scrollController => controller.scrollController;

  AccountService accountService = Get.find<AccountService>();

  @override
  void onInit() {
    super.onInit();

    hideTopBar = !Pref.useSideBar && Pref.hideTopBar;
    if (hideTopBar) {
      final mainCtr = Get.find<MainController>();
      switch (mainCtr.barHideType) {
        case .instant:
          showTopBar = RxBool(true);
        case .sync:
          mainCtr.barOffset ??= RxDouble(0.0);
      }
    }

    if (enableSearchWord) {
      lateCheckSearchAt = DateTime.now().millisecondsSinceEpoch;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isClosed) {
          querySearchDefault();
        }
      });
    }

    setTabConfig();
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

  void setTabConfig() {
    final rawTabs = GStorage.setting.get(SettingBoxKey.tabBarSort) as List?;
    if (rawTabs != null && rawTabs.isNotEmpty) {
      final seen = <HomeTabType>{};
      final filtered = <HomeTabType>[];
      for (final i in rawTabs) {
        if (i is int && i >= 0 && i < HomeTabType.values.length) {
          final tab = HomeTabType.values[i];
          if (seen.add(tab)) {
            filtered.add(tab);
          }
        }
      }
      tabs = filtered.isEmpty ? HomeTabType.values : filtered;
    } else {
      tabs = HomeTabType.values;
    }

    tabController = TabController(
      initialIndex: max(0, tabs.indexOf(HomeTabType.rcmd)),
      length: tabs.length,
      vsync: this,
    );
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }

  Future<void> querySearchDefault() async {
    try {
      final res = await Request().get(
        Api.searchDefault,
        queryParameters: await WbiSign.makSign({'web_location': 333.1365}),
        options: Options(extra: const {'silent': true}),
      );
      if (isClosed) return;
      if (res.data['code'] == 0) {
        defaultSearch.value = res.data['data']?['name'] ?? '';
        // defaultSearch.value = res.data['data']?['show_name'] ?? '';
      }
    } catch (_) {}
  }
}
