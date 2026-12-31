import 'package:PiliPlus/models/common/live/live_search_type.dart';
import 'package:PiliPlus/pages/live_search/child/controller.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LiveSearchController extends GetxController
    with GetSingleTickerProviderStateMixin {
  late final TabController tabController;
  final editingController = TextEditingController();
  final focusNode = FocusNode();

  final mid = Get.parameters['mid'];
  final uname = Get.parameters['uname'];

  final RxBool hasData = false.obs;
  final RxList<int> counts = <int>[-1, -1].obs;

  final String _roomTag = Utils.generateRandomString(8);
  final String _userTag = Utils.generateRandomString(8);

  late final roomCtr = Get.put(
    LiveSearchChildController(this, LiveSearchType.room),
    tag: _roomTag,
  );
  late final userCtr = Get.put(
    LiveSearchChildController(this, LiveSearchType.user),
    tag: _userTag,
  );

  @override
  void onInit() {
    super.onInit();
    tabController = TabController(vsync: this, length: 2);
  }

  void onClear() {
    if (editingController.value.text.isNotEmpty) {
      editingController.clear();
      counts.value = <int>[-1, -1];
      hasData.value = false;
      focusNode.requestFocus();
    } else {
      Get.back();
    }
  }

  void submit() {
    if (editingController.text.isNotEmpty) {
      if (IdUtils.digitOnlyRegExp.hasMatch(editingController.text)) {
        final roomId = int.tryParse(editingController.text);
        if (roomId != null) {
          PageUtils.toLiveRoom(roomId);
          return;
        }
      }
      hasData.value = true;
      roomCtr
        ..scrollController.jumpToTop()
        ..onReload();
      userCtr
        ..scrollController.jumpToTop()
        ..onReload();
    }
  }

  @override
  void onClose() {
    if (Get.isRegistered<LiveSearchChildController>(tag: _roomTag)) {
      Get.delete<LiveSearchChildController>(tag: _roomTag);
    }
    if (Get.isRegistered<LiveSearchChildController>(tag: _userTag)) {
      Get.delete<LiveSearchChildController>(tag: _userTag);
    }
    editingController.dispose();
    focusNode.dispose();
    tabController.dispose();
    super.onClose();
  }
}
