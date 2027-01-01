import 'dart:async';
import 'dart:math' show max;

import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/fav_order_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/data.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/common/multi_select/multi_select_controller.dart';
import 'package:PiliPlus/pages/common/page_order/page_order_mixin.dart';
import 'package:PiliPlus/pages/common/play_all_btn_mixin.dart';
import 'package:PiliPlus/pages/fav_sort/view.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/widgets.dart' show Text, ValueChanged;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

mixin BaseFavController
    on
        CommonListController<FavDetailData, FavDetailItemModel>,
        DeleteItemMixin<FavDetailData, FavDetailItemModel> {
  bool get isOwner;
  int get mediaId;

  ValueChanged<int>? updateCount;

  void onViewFav(FavDetailItemModel item, int? index);

  final _cancelingKeys = <String>{};

  Future<void> onCancelFav(int index, int id, int type) async {
    final key = '$id:$type';
    if (!_cancelingKeys.add(key)) return;
    try {
      final res = await FavHttp.favVideo(
        resources: key,
        delIds: mediaId.toString(),
      );
      if (isClosed) return;
      if (res.isSuccess) {
        var removed = 0;
        if (loadingState.value.dataOrNull case final data?) {
          final before = data.length;
          data.removeWhere((item) => item.id == id && item.type == type);
          removed = before - data.length;
          if (removed > 0) {
            loadingState.refresh();
          }
        }
        if (removed > 0) {
          updateCount?.call(removed);
        }
        SmartDialog.showToast('取消收藏');
      } else {
        res.toast();
      }
    } finally {
      _cancelingKeys.remove(key);
    }
  }

  @override
  void onRemove() {
    final context = Get.context;
    if (context == null) return;
    showConfirmDialog(
      context: context,
      title: const Text('提示'),
      content: const Text('确认删除所选收藏吗？'),
      onConfirm: () async {
        if (isClosed || loadingState.value.dataOrNull == null) return;
        final removeList = allChecked.toSet();
        if (removeList.isEmpty) return;
        final res = await FavHttp.favVideo(
          resources: removeList
              .map((item) => '${item.id}:${item.type}')
              .join(','),
          delIds: mediaId.toString(),
        );
        if (isClosed) return;
        if (res.isSuccess) {
          if (loadingState.value.dataOrNull case final data?) {
            final actualRemoved = data.where(removeList.contains).length;
            if (actualRemoved > 0) {
              updateCount?.call(actualRemoved);
            }
          }
          afterDelete(removeList);
          SmartDialog.showToast('取消收藏');
        } else {
          res.toast();
        }
      },
    );
  }
}

class FavDetailController
    extends MultiSelectController<FavDetailData, FavDetailItemModel>
    with BaseFavController, PlayAllBtnMixin, PageOrderMixin {
  @override
  late int mediaId;
  late String heroTag;
  final Rx<FavFolderInfo> folderInfo = FavFolderInfo().obs;
  final RxBool _isOwner = false.obs;
  final Rx<FavOrderType> order = FavOrderType.mtime.obs;

  @override
  bool get isOwner => _isOwner.value;

  late final account = Accounts.main;

  @override
  int get count => folderInfo.value.mediaCount;

  @override
  int get ps => _ps;

  static const _ps = 20;

  @override
  void onInit() {
    super.onInit();

    mediaId = int.tryParse(Get.parameters['mediaId'] ?? '') ?? 0;
    heroTag = Get.parameters['heroTag'] ?? Utils.makeHeroTag(mediaId);

    queryData();
  }

  @override
  bool get hasFooter => true;

  @override
  List<FavDetailItemModel>? getDataList(FavDetailData response) {
    if (pageDesc) {
      if (page == 1) {
        isEnd = true;
      }
    } else if (response.hasMore == false) {
      isEnd = true;
    }
    return response.medias;
  }

  @override
  void checkIsEnd(int length) {
    if (length >= folderInfo.value.mediaCount) {
      isEnd = true;
    }
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<FavDetailData> response) {
    if (isRefresh) {
      FavDetailData data = response.response;
      if (data.info case final info?) {
        folderInfo.value = info;
        _isOwner.value = info.mid == account.mid;
      }
    }
    return false;
  }

  @override
  ValueChanged<int>? get updateCount =>
      (count) => folderInfo
        ..value.mediaCount = max(0, folderInfo.value.mediaCount - count)
        ..refresh();

  @override
  Future<LoadingState<FavDetailData>> customGetData() =>
      FavHttp.userFavFolderDetail(
        pn: page,
        ps: _ps,
        mediaId: mediaId,
        order: order.value,
        pageDesc: pageDesc,
      );

  void toViewPlayAll() {
    if (loadingState.value case Success(:final response)) {
      if (response == null || response.isEmpty) return;

      for (FavDetailItemModel element in response) {
        if (element.ugc?.firstCid == null) {
          continue;
        } else {
          onViewFav(element, null);
          break;
        }
      }
    }
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    if (enableMultiSelect.value || checkedCount != 0) {
      handleSelect();
      rxCount.value = 0;
      enableMultiSelect.value = false;
    }
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    scrollController.jumpToTop();
    return super.onReload();
  }

  bool _isFavLoading = false;

  Future<void> onFav(bool isFav) async {
    if (_isFavLoading) return;
    if (!account.isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    _isFavLoading = true;
    try {
      final res = isFav
          ? await FavHttp.unfavFavFolder(mediaId)
          : await FavHttp.favFavFolder(mediaId);
      if (isClosed) return;
      if (res.isSuccess) {
        folderInfo
          ..value.favState = isFav ? 0 : 1
          ..refresh();
        SmartDialog.showToast('${isFav ? '取消' : ''}收藏成功');
      } else {
        res.toast();
      }
    } finally {
      _isFavLoading = false;
    }
  }

  Timer? _cleanFavTimer;

  Future<void> cleanFav() async {
    final res = await FavHttp.cleanFav(mediaId: mediaId);
    if (isClosed) return;
    if (res.isSuccess) {
      SmartDialog.showToast('清除成功');
      _cleanFavTimer?.cancel();
      _cleanFavTimer = Timer(const Duration(milliseconds: 200), () {
        _cleanFavTimer = null;
        if (!isClosed) onReload();
      });
    } else {
      res.toast();
    }
  }

  @override
  void onClose() {
    _cleanFavTimer?.cancel();
    _cleanFavTimer = null;
    super.onClose();
  }

  void onSort() {
    if (loadingState.value case Success(:final response)) {
      if (response != null && response.isNotEmpty) {
        if (folderInfo.value.mediaCount > 1000) {
          SmartDialog.showToast('内容太多啦！超过1000不支持排序');
          return;
        }
        Get.to(FavSortPage(favDetailController: this));
      }
    }
  }

  @override
  void onViewFav(FavDetailItemModel item, int? index) {
    final cid = item.ugc?.firstCid;
    if (cid == null) {
      SmartDialog.showToast('视频已失效');
      return;
    }
    final folder = folderInfo.value;
    // TODO: dimension
    PageUtils.toVideoPage(
      bvid: item.bvid,
      cid: cid,
      cover: item.cover,
      title: item.title,
      dimension: null,
      extraArguments: isPlayAll.value
          ? {
              'sourceType': SourceType.fav,
              'mediaId': folder.id,
              'oid': item.id,
              'favTitle': folder.title,
              'count': folder.mediaCount,
              'desc': !pageDesc,
              if (index != null) 'isContinuePlaying': index != 0,
              'isOwner': isOwner,
            }
          : null,
    );
  }
}
