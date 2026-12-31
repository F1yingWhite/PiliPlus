import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/models/common/follow_order_type.dart';
import 'package:PiliPlus/models/member/tags.dart';
import 'package:PiliPlus/pages/follow/child/child_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FollowController extends GetxController with GetTickerProviderStateMixin {
  final String tag;
  FollowController(this.tag);

  late final int mid;
  late final RxnString name;
  late final bool isOwner;

  late final Rx<LoadingState> followState = LoadingState.loading().obs;
  late final RxList<MemberTagItemModel> tabs = <MemberTagItemModel>[].obs;
  TabController? tabController;
  final List<TabController> _pendingDisposeControllers = [];

  late final Rx<FollowOrderType> orderType = Pref.followOrderType.obs;

  void toggleOrderType() {
    final FollowOrderType type = orderType.value == .def ? .attention : .def;
    orderType.value = type;
    for (var e in tabs) {
      try {
        Get.find<FollowChildController>(tag: '$tag${e.tagid}').onReload();
      } catch (_) {}
    }
    GStorage.setting.put(SettingBoxKey.followOrderType, type.index);
  }

  @override
  void onInit() {
    super.onInit();
    final Map? args = Get.arguments;
    final ownerMid = Accounts.main.mid;
    final int? mid = args?['mid'];
    this.mid = mid ?? ownerMid;
    isOwner = ownerMid == this.mid;
    if (isOwner) {
      queryFollowUpTags();
    } else {
      final String? name = args?['name'];
      this.name = RxnString(name);
      if (name == null) {
        _queryUserName();
      }
    }
  }

  Future<void> _queryUserName() async {
    final res = await MemberHttp.memberCardInfo(mid: mid);
    if (isClosed) return;
    name.value = res.dataOrNull?.card?.name;
  }

  Future<void> queryFollowUpTags() async {
    final res = await MemberHttp.followUpTags();
    if (isClosed) return;
    if (res case Success(:final response)) {
      tabs
        ..assign(MemberTagItemModel(name: '全部关注'))
        ..addAll(response);
      onInitTab();
      followState.value = Success(tabs.hashCode);
    } else {
      followState.value = res;
    }
  }

  void onInitTab() {
    int initialIndex = 0;
    final oldController = tabController;
    if (oldController != null) {
      initialIndex = tabs.isEmpty
          ? 0
          : oldController.index.clamp(0, tabs.length - 1);
      _pendingDisposeControllers.add(oldController);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pendingDisposeControllers.remove(oldController)) {
          oldController.dispose();
        }
      });
    }
    tabController = TabController(
      initialIndex: initialIndex,
      length: tabs.length,
      vsync: this,
    );
  }

  void onCreateFavTag(({int tagid, String tagName}) res) {
    if (isClosed) return;
    if (followState.value.isSuccess) {
      tabs.add(MemberTagItemModel.fromCreate(res));
      onInitTab();
      followState.refresh();
    } else {
      followState.value = LoadingState.loading();
      queryFollowUpTags();
    }
  }

  Future<void> onUpdateTag(MemberTagItemModel item, String tagName) async {
    final res = await MemberHttp.updateFollowTag(item.tagid!, tagName);
    if (isClosed) return;
    if (res.isSuccess) {
      item.name = tagName;
      tabs.refresh();
      SmartDialog.showToast('修改成功');
    } else {
      res.toast();
    }
  }

  Future<void> onDelTag(int index, int tagid) async {
    final res = await MemberHttp.delFollowTag(tagid);
    if (isClosed) return;
    if (res.isSuccess) {
      final removeIdx = tabs.indexWhere((e) => e.tagid == tagid);
      if (removeIdx != -1) {
        tabs.removeAt(removeIdx);
        onInitTab();
        followState.refresh();
      }
      SmartDialog.showToast('删除成功');
    } else {
      res.toast();
    }
  }

  @override
  void onClose() {
    for (final controller in _pendingDisposeControllers) {
      controller.dispose();
    }
    _pendingDisposeControllers.clear();
    tabController?.dispose();
    tabController = null;
    super.onClose();
  }
}
