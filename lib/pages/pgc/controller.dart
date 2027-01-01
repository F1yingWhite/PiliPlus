import 'dart:math' as math;

import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/pgc.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models_new/fav/fav_pgc/list.dart';
import 'package:PiliPlus/models_new/pgc/pgc_index_result/list.dart';
import 'package:PiliPlus/models_new/pgc/pgc_timeline/result.dart';
import 'package:PiliPlus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/widgets.dart' show ScrollController;
import 'package:get/get.dart';

class PgcController
    extends CommonListController<List<PgcIndexItem>?, PgcIndexItem>
    with AccountMixin, RefreshImplMixin {
  PgcController({required this.tabType})
    : indexType = tabType == HomeTabType.cinema ? 102 : null;

  final HomeTabType tabType;
  final int? indexType;

  late final showPgcTimeline =
      tabType == HomeTabType.bangumi && Pref.showPgcTimeline;

  @override
  final accountService = Get.find<AccountService>();

  @override
  void onInit() {
    super.onInit();

    queryData();
    queryPgcFollow();
    if (showPgcTimeline) {
      queryPgcTimeline();
    }
  }

  @override
  Future<void> onRefresh() {
    if (accountService.isLogin.value) {
      _refreshPgcFollow();
    }
    if (showPgcTimeline) {
      queryPgcTimeline();
    }
    return super.onRefresh();
  }

  void _refreshPgcFollow() {
    followPage = 1;
    followEnd = false;
    queryPgcFollow();
  }

  // follow
  int _followReqGen = 0;
  late int followPage = 1;
  late RxInt followCount = (-1).obs;
  late bool followLoading = false;
  late bool followEnd = false;
  late Rx<LoadingState<List<FavPgcItemModel>?>> followState =
      LoadingState<List<FavPgcItemModel>?>.loading().obs;
  final followController = ScrollController();

  // timeline
  late Rx<LoadingState<List<TimelineResult>?>> timelineState =
      LoadingState<List<TimelineResult>?>.loading().obs;

  Future<void> queryPgcTimeline() async {
    final res = await Future.wait([
      PgcHttp.pgcTimeline(types: 1, before: 6, after: 6),
      PgcHttp.pgcTimeline(types: 4, before: 6, after: 6),
    ]);
    if (isClosed) return;
    if (!res.first.isSuccess && !res[1].isSuccess) {
      timelineState.value = res.first;
      return;
    }
    final list1 = res.first.dataOrNull;
    final list2 = res[1].dataOrNull;
    if (list1 != null &&
        list2 != null &&
        list1.isNotEmpty &&
        list2.isNotEmpty) {
      final len = math.min(list1.length, list2.length);
      for (var i = 0; i < len; i++) {
        list1[i].addAll(list2[i]);
      }
    }
    timelineState.value = Success(
      (list1 != null && list1.isNotEmpty) ? list1 : list2,
    );
  }

  // 我的订阅
  Future<void> queryPgcFollow([bool isRefresh = true]) async {
    if (!accountService.isLogin.value ||
        (!isRefresh && (followLoading || followEnd))) {
      return;
    }
    if (isRefresh) {
      followPage = 1;
      followEnd = false;
    }
    final reqGen = ++_followReqGen;
    followLoading = true;
    try {
      final res = await FavHttp.favPgc(
        type: tabType == HomeTabType.bangumi ? 1 : 2,
        pn: followPage,
      );
      if (isClosed ||
          reqGen != _followReqGen ||
          !accountService.isLogin.value) {
        return;
      }

      if (res case Success(:final response)) {
        final list = response.list;
        followCount.value = response.total ?? -1;

        if (list == null || list.isEmpty) {
          followEnd = true;
          if (isRefresh) {
            followState.value = Success(list);
          }
          return;
        }

        if (isRefresh) {
          if (followCount.value >= 0 && list.length >= followCount.value) {
            followEnd = true;
          }
          followState.value = Success(list);
          if (followController.hasClients) {
            followController.jumpToTop();
          }
        } else if (followState.value case Success(:final response?)) {
          final currentList = response..addAll(list);
          if (followCount.value >= 0 &&
              currentList.length >= followCount.value) {
            followEnd = true;
          }
          followState.refresh();
        }
        followPage++;
      } else if (isRefresh) {
        followState.value = res as Error;
      }
    } finally {
      if (reqGen == _followReqGen) {
        followLoading = false;
      }
    }
  }

  @override
  Future<LoadingState<List<PgcIndexItem>?>> customGetData() => PgcHttp.pgcIndex(
    page: page,
    indexType: indexType,
  );

  @override
  void onClose() {
    followController.dispose();
    super.onClose();
  }

  @override
  void onChangeAccount(bool isLogin) {
    if (isLogin) {
      _refreshPgcFollow();
    } else {
      _followReqGen++;
      followLoading = false;
      followPage = 1;
      followEnd = false;
      followCount.value = -1;
      followState.value = LoadingState.loading();
    }
  }
}
