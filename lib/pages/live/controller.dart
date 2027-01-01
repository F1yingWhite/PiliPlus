import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/card_list.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/data.dart';
import 'package:PiliPlus/models_new/live/live_second_list/data.dart';
import 'package:PiliPlus/models_new/live/live_second_list/tag.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:flutter/widgets.dart' show ScrollController;
import 'package:get/get.dart';

class LiveController extends CommonListController
    with AccountMixin, RefreshImplMixin {
  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  int? count;

  // area
  int? areaId;
  String? sortType;
  int? parentAreaId;
  final RxInt areaIndex = 0.obs;

  // tag
  final RxInt tagIndex = 0.obs;
  List<LiveSecondTag>? newTags;

  double _topHeight = 0.0;
  void onTopHeightChanged(double value) {
    _topHeight = value;
  }

  final Rx<Pair<LiveCardList?, LiveCardList?>> topState =
      Pair<LiveCardList?, LiveCardList?>(first: null, second: null).obs;

  final followController = ScrollController();

  final RxBool showFirstFrame = false.obs;

  @override
  void checkIsEnd(int length) {
    if (count != null && length >= count!) {
      isEnd = true;
    }
  }

  @override
  List? getDataList(response) {
    return response.cardList;
  }

  @override
  bool customHandleResponse(bool isRefresh, Success response) {
    final res = response.response;
    if (res is LiveIndexData && res.hasMore == 0) {
      isEnd = true;
    }
    if (isRefresh) {
      if (res is LiveIndexData) {
        topState.value = Pair(
          first: res.followItem,
          second: res.areaItem,
        );
      } else if (res is LiveSecondData) {
        count = res.count;
        newTags = res.newTags;
        if (sortType != null) {
          tagIndex.value =
              newTags?.indexWhere((e) => e.sortType == sortType) ?? -1;
        }
      }
    }
    return false;
  }

  @override
  Future<LoadingState> customGetData() {
    if (areaIndex.value != 0) {
      return LiveHttp.liveSecondList(
        pn: page,
        areaId: areaId,
        parentAreaId: parentAreaId,
        sortType: sortType,
      );
    }
    return LiveHttp.liveFeedIndex(pn: page);
  }

  void _jumpFollowToTop() {
    if (!isClosed && followController.hasClients) {
      followController.jumpToTop();
    }
  }

  int _topReqGen = 0;

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    count = null;
    page = 1;
    isEnd = false;
    if (areaIndex.value != 0) {
      queryTop().whenComplete(_jumpFollowToTop);
      return queryData();
    }
    return queryData().whenComplete(_jumpFollowToTop);
  }

  Future<void> queryTop() async {
    final gen = ++_topReqGen;
    final res = await LiveHttp.liveFeedIndex(pn: 1, moduleSelect: true);
    if (isClosed || gen != _topReqGen) return;
    if (res case Success(:final response)) {
      topState.value = Pair(
        first: response.followItem,
        second: response.areaItem,
      );
      final idx = response.areaItem?.cardData?.areaEntranceV3?.list?.indexWhere(
        (e) => e.areaV2Id == areaId && e.areaV2ParentId == parentAreaId,
      );
      if (idx != null && idx >= 0) {
        areaIndex.value = idx + 1;
      } else if (areaIndex.value != 0) {
        areaIndex.value = 0;
        areaId = null;
        parentAreaId = null;
        sortType = null;
        newTags = null;
        tagIndex.value = 0;
        onReload();
      } else {
        areaIndex.value = 0;
      }
    }
  }

  void onSelectArea(int index, CardLiveItem? cardLiveItem) {
    if (isLoading) {
      return; // areaIndex conflict
    }
    if (index == areaIndex.value) {
      return;
    }
    _topReqGen++;
    tagIndex.value = 0;
    newTags = null;
    sortType = null;
    areaIndex.value = index;
    areaId = cardLiveItem?.areaV2Id;
    parentAreaId = cardLiveItem?.areaV2ParentId;

    _onSelectAreaTag();
  }

  void onSelectTag(int index, String? sortType) {
    if (isLoading) {
      return;
    }
    tagIndex.value = index;
    this.sortType = sortType;

    _onSelectAreaTag();
  }

  void _onSelectAreaTag() {
    count = null;
    page = 1;
    isEnd = false;
    queryData().whenComplete(_jumpToListTop);
  }

  void _jumpToListTop() {
    if (!isClosed &&
        scrollController.hasClients &&
        scrollController.position.pixels > _topHeight) {
      scrollController.jumpTo(_topHeight);
    }
  }

  @override
  void onChangeAccount(bool isLogin) => onReload();

  @override
  void onClose() {
    followController.dispose();
    super.onClose();
  }
}
