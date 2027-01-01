import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/models/common/later_view_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models_new/later/data.dart';
import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart'
    show CommonListController;
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/common/multi_select/multi_select_controller.dart';
import 'package:PiliPlus/pages/later/base_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

mixin BaseLaterController
    on
        CommonListController<LaterData, LaterItemModel>,
        CommonMultiSelectMixin<LaterItemModel>,
        DeleteItemMixin<LaterData, LaterItemModel> {
  ValueChanged<int>? updateCount;

  bool _isRemoving = false;
  final Set<int> _deletingAids = <int>{};

  void syncSiblingLaterTabs(
    Iterable<LaterItemModel> removedItems, {
    Set<int>? fallbackAids,
  }) {
    final removedAids = <int>{
      ...removedItems.map((e) => e.aid).nonNulls,
      ...?fallbackAids,
    };
    if (removedAids.isEmpty) return;

    final selfType = this is LaterController
        ? (this as LaterController).laterViewType
        : null;
    final unfinishedRemovedCount = removedItems
        .where((e) => e.progress != -1)
        .length;

    for (final viewType in LaterViewType.values) {
      if (viewType == selfType) continue;
      final tag = viewType.type.toString();
      if (!Get.isRegistered<LaterController>(tag: tag)) continue;
      final otherCtr = Get.find<LaterController>(tag: tag);
      if (otherCtr.isClosed) continue;

      var removedFromList = 0;
      if (otherCtr.loadingState.value.dataOrNull case final otherData?) {
        final before = otherData.length;
        otherData.removeWhere(
          (e) => e.aid != null && removedAids.contains(e.aid),
        );
        removedFromList = before - otherData.length;
        if (removedFromList > 0) {
          if (otherData.isNotEmpty || otherCtr.isEnd) {
            otherCtr.loadingState.refresh();
          } else {
            otherCtr.onReload();
          }
        }
      }

      final int countDelta;
      if (otherCtr.isEnd) {
        countDelta = removedFromList;
      } else if (viewType == LaterViewType.all) {
        countDelta = removedAids.length;
      } else if (viewType == LaterViewType.unfinished) {
        countDelta = removedFromList > unfinishedRemovedCount
            ? removedFromList
            : unfinishedRemovedCount;
      } else {
        countDelta = removedFromList;
      }
      if (countDelta > 0) {
        otherCtr.updateCount?.call(countDelta);
      }
    }
  }

  @override
  void onRemove() {
    final context = Get.context;
    if (context == null || _isRemoving) return;
    showConfirmDialog(
      context: context,
      title: const Text('提示'),
      content: const Text('确认删除所选稍后再看吗？'),
      onConfirm: () async {
        if (_isRemoving || isClosed || loadingState.value.dataOrNull == null) {
          return;
        }
        final removeList = allChecked.toSet();
        if (removeList.isEmpty) return;
        _isRemoving = true;
        SmartDialog.showLoading(msg: '请求中');
        final LoadingState res;
        try {
          res = await UserHttp.toViewDel(
            aids: removeList.map((item) => item.aid).join(','),
          );
        } finally {
          SmartDialog.dismiss(status: SmartStatus.loading);
          _isRemoving = false;
        }
        if (isClosed) return;
        if (res.isSuccess) {
          final removedCount =
              loadingState.value.dataOrNull
                  ?.where(removeList.contains)
                  .length ??
              removeList.length;
          if (removedCount > 0) {
            updateCount?.call(removedCount);
          }
          afterDelete(removeList);
          syncSiblingLaterTabs(removeList);
        } else {
          res.toast();
        }
      },
    );
  }

  // single
  void toViewDel(BuildContext context, int index, int aid) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('提示'),
        content: const Text('即将移除该视频，确定是否移除'),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () async {
              Get.back();
              if (!_deletingAids.add(aid)) return;
              final LoadingState res;
              try {
                res = await UserHttp.toViewDel(aids: aid);
              } finally {
                _deletingAids.remove(aid);
              }
              if (isClosed) return;
              if (res.isSuccess) {
                var removedItems = const <LaterItemModel>{};
                if (loadingState.value.dataOrNull case final data?) {
                  removedItems = data.where((e) => e.aid == aid).toSet();
                  data.removeWhere((e) => e.aid == aid);
                  if (data.isNotEmpty || isEnd) {
                    loadingState.refresh();
                  } else {
                    onReload();
                  }
                }
                updateCount?.call(
                  removedItems.isNotEmpty ? removedItems.length : 1,
                );
                syncSiblingLaterTabs(removedItems, fallbackAids: {aid});
              } else {
                res.toast();
              }
            },
            child: const Text('确认移除'),
          ),
        ],
      ),
    );
  }
}

class LaterController extends MultiSelectController<LaterData, LaterItemModel>
    with BaseLaterController {
  LaterController(this.laterViewType);
  final LaterViewType laterViewType;

  late final mid = Accounts.main.mid;

  final RxBool asc = false.obs;

  final LaterBaseController baseCtr = Get.put(LaterBaseController());

  @override
  RxBool get enableMultiSelect => baseCtr.enableMultiSelect;

  @override
  RxInt get rxCount => baseCtr.checkedCount;

  @override
  Future<LoadingState<LaterData>> customGetData() => UserHttp.seeYouLater(
    page: page,
    viewed: laterViewType.type,
    asc: asc.value,
  );

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  List<LaterItemModel>? getDataList(response) {
    baseCtr.counts[laterViewType.index] = response.count ?? 0;
    return response.list;
  }

  @override
  void checkIsEnd(int length) {
    if (length >= baseCtr.counts[laterViewType.index]) {
      isEnd = true;
    }
  }

  // 一键清空
  void toViewClear(BuildContext context, [int? cleanType]) {
    String content = switch (cleanType) {
      1 => '确定清空已失效视频吗？',
      2 => '确定清空已看完视频吗？',
      _ => '确定清空稍后再看列表吗？',
    };
    showConfirmDialog(
      context: context,
      title: const Text('确认'),
      content: Text(content),
      onConfirm: () async {
        final res = await UserHttp.toViewClear(cleanType);
        if (isClosed) return;
        if (res.isSuccess) {
          onReload();
          final restTypes = List<LaterViewType>.from(LaterViewType.values)
            ..remove(laterViewType);
          for (final item in restTypes) {
            final tag = item.type.toString();
            if (Get.isRegistered<LaterController>(tag: tag)) {
              Get.find<LaterController>(tag: tag).onReload();
            }
          }
          SmartDialog.showToast('已清空');
        } else {
          res.toast();
        }
      },
    );
  }

  // 稍后再看播放全部
  void toViewPlayAll() {
    if (loadingState.value case Success(:final response)) {
      if (response == null || response.isEmpty) return;

      for (LaterItemModel item in response) {
        if (item.cid == null || item.pgcLabel?.isNotEmpty == true) {
          continue;
        } else {
          PageUtils.toVideoPage(
            bvid: item.bvid,
            cid: item.cid!,
            cover: item.pic,
            title: item.title,
            dimension: item.dimension,
            extraArguments: {
              'sourceType': SourceType.watchLater,
              'count': baseCtr.counts[LaterViewType.all.index],
              'favTitle': '稍后再看',
              'mediaId': mid,
              'desc': asc.value,
            },
          );
          break;
        }
      }
    }
  }

  @override
  ValueChanged<int>? get updateCount => (count) {
    final current = baseCtr.counts[laterViewType.index];
    if (current < 0) return;
    final next = current - count;
    baseCtr.counts[laterViewType.index] = next < 0 ? 0 : next;
  };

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
}
