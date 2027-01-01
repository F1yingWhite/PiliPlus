import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_feed/item.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_feed/topic_card_list.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_feed/topic_sort_by_conf.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_top/top_details.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class DynTopicController
    extends CommonListController<TopicCardList?, TopicCardItem> {
  final topicId = Get.parameters['id'] ?? '';
  String topicName = Get.parameters['name'] ?? '';

  int sortBy = 0;
  String? offset;
  final topicSortByConf = Rxn<TopicSortByConf>();

  double? appbarOffset;

  // top
  final isFav = false.obs;
  final isLike = false.obs;
  bool _isFavLoading = false;
  bool _isLikeLoading = false;
  bool _isFolding = false;
  Rx<LoadingState<TopDetails?>> topState =
      LoadingState<TopDetails?>.loading().obs;

  late final isLogin = Accounts.main.isLogin;

  @override
  void onInit() {
    super.onInit();
    if (topicId.isEmpty) {
      topState.value = const Error('参数错误');
      loadingState.value = const Error('参数错误');
      return;
    }
    queryTop();
    queryData();
  }

  Future<void> queryTop() async {
    if (topicId.isEmpty) {
      topState.value = const Error('参数错误');
      return;
    }
    final res = await DynamicsHttp.topicTop(topicId: topicId);
    if (isClosed) return;
    topState.value = res;
    if (res case Success(:final response)) {
      if (response?.topicItem case final topicItem?) {
        topicName = topicItem.name;
        isFav.value = topicItem.isFav ?? false;
        isLike.value = topicItem.isLike ?? false;
      }
    }
  }

  @override
  List<TopicCardItem>? getDataList(TopicCardList? response) {
    if (response != null) {
      offset = response.offset;
      topicSortByConf.value = response.topicSortByConf;
      sortBy = response.topicSortByConf?.showSortBy ?? 0;
      if (response.hasMore == false) {
        isEnd = true;
      }
      return response.items;
    }
    return null;
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    offset = '';
    queryTop();
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    if (appbarOffset != null) {
      if (scrollController.hasClients &&
          scrollController.offset > appbarOffset!) {
        scrollController.jumpTo(appbarOffset!);
      }
    } else {
      scrollController.jumpToTop();
    }
    return super.onReload();
  }

  @override
  Future<LoadingState<TopicCardList?>> customGetData() {
    if (topicId.isEmpty) {
      return Future.value(const Error('参数错误'));
    }
    return DynamicsHttp.topicFeed(
      topicId: topicId,
      offset: offset,
      sortBy: sortBy,
    );
  }

  void onSort(int sortBy) {
    this.sortBy = sortBy;
    onReload();
  }

  Future<void> onFav() async {
    if (topicId.isEmpty) return;
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    if (_isFavLoading) return;
    _isFavLoading = true;
    try {
      final isFav = this.isFav.value;
      final res = isFav
          ? await FavHttp.delFavTopic(topicId)
          : await FavHttp.addFavTopic(topicId);
      if (isClosed) return;
      if (res.isSuccess) {
        if (topState.value.dataOrNull?.topicItem case final topicItem?) {
          if (isFav) {
            topicItem.fav -= 1;
          } else {
            topicItem.fav += 1;
          }
        }
        this.isFav.toggle();
      } else {
        res.toast();
      }
    } finally {
      _isFavLoading = false;
    }
  }

  Future<void> onLike() async {
    if (topicId.isEmpty) return;
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    if (_isLikeLoading) return;
    _isLikeLoading = true;
    try {
      final isLike = this.isLike.value;
      final res = await FavHttp.likeTopic(topicId, isLike);
      if (isClosed) return;
      if (res.isSuccess) {
        if (topState.value.dataOrNull?.topicItem case final topicItem?) {
          if (isLike) {
            topicItem.like -= 1;
          } else {
            topicItem.like += 1;
          }
        }
        this.isLike.toggle();
      } else {
        res.toast();
      }
    } finally {
      _isLikeLoading = false;
    }
  }

  Future<void> topicFold() async {
    if (topicId.isEmpty) return;
    if (_isFolding) return;
    _isFolding = true;
    try {
      final res = await DynamicsHttp.topicFold(
        topicId: topicId,
        sortBy: sortBy,
      );
      if (isClosed) return;
      if (res case Success(:final response)) {
        if (response?.items case final items? when items.isNotEmpty) {
          if (loadingState.value.dataOrNull case final data?) {
            if (data.isNotEmpty && data.last.foldCardItem != null) {
              data.removeLast();
            }
            data.addAll(items);
            loadingState.refresh();
          }
        }
      }
    } finally {
      _isFolding = false;
    }
  }
}
