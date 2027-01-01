import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_info_by_user/shield_user_list.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LiveDmBlockController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final roomId = Get.parameters['roomId'] ?? '';
  LiveRoomController? _controller;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is LiveRoomController) {
      _controller = args;
    }
    tabController = TabController(length: 2, vsync: this);
    queryData();
  }

  late final TabController tabController;

  bool _isLoaded = false;
  bool _isAdding = false;
  final Set<Object> _removingItems = <Object>{};
  final RxList<String> keywordList = <String>[].obs;
  final RxList<ShieldUserList> shieldUserList = <ShieldUserList>[].obs;

  Future<void> queryData() async {
    if (roomId.isEmpty) return;
    final res = await LiveHttp.getLiveInfoByUser(roomId);
    if (isClosed) return;
    if (res case Success(:final response)) {
      _isLoaded = true;
      final shieldInfo = response.shieldInfo;
      if (shieldInfo == null) return;
      if (shieldInfo.keywordList case final list? when list.isNotEmpty) {
        keywordList.addAll(list);
      }
      if (shieldInfo.shieldUserList case final list? when list.isNotEmpty) {
        shieldUserList.addAll(list);
      }
    } else {
      res.toast();
    }
  }

  void _updateLiveRoomRules() {
    if (_isLoaded && _controller != null && !_controller!.isClosed) {
      _controller!.updateBlockRules(
        keywordList.rawValue,
        shieldUserList.map((e) => e.uid),
      );
    }
    _controller = null;
  }

  Future<void> addShieldKeyword(bool isKeyword, String value) async {
    if (roomId.isEmpty || _isAdding) return;
    if (isKeyword) {
      if (keywordList.contains(value)) return;
    } else {
      final uid = int.tryParse(value);
      if (uid != null && shieldUserList.any((e) => e.uid == uid)) return;
    }
    _isAdding = true;
    try {
      if (isKeyword) {
        final res = await LiveHttp.addShieldKeyword(keyword: value);
        if (isClosed) return;
        if (res.isSuccess) {
          if (!keywordList.contains(value)) {
            keywordList.insert(0, value);
          }
        } else {
          res.toast();
        }
      } else {
        final res = await LiveHttp.liveShieldUser(
          uid: value,
          roomid: roomId,
          type: 1,
        );
        if (isClosed) return;
        if (res case Success(:final response)) {
          if (!shieldUserList.any((e) => e.uid == response.uid)) {
            shieldUserList.insert(0, response);
          }
        } else {
          res.toast();
        }
      }
    } finally {
      _isAdding = false;
    }
  }

  Future<void> onRemove(int index, Object item) async {
    assert(item is ShieldUserList || item is String);
    if (roomId.isEmpty) return;
    final Object key = item is ShieldUserList ? item.uid : item;
    if (!_removingItems.add(key)) return;
    try {
      if (item is ShieldUserList) {
        final res = await LiveHttp.liveShieldUser(
          uid: item.uid,
          roomid: roomId,
          type: 0,
        );
        if (isClosed) return;
        if (res.isSuccess) {
          shieldUserList.remove(item);
        } else {
          res.toast();
        }
      } else {
        final res = await LiveHttp.delShieldKeyword(keyword: item as String);
        if (isClosed) return;
        if (res.isSuccess) {
          keywordList.remove(item);
        } else {
          res.toast();
        }
      }
    } finally {
      _removingItems.remove(key);
    }
  }

  @override
  void onClose() {
    _updateLiveRoomRules();
    tabController.dispose();
    super.onClose();
  }
}
