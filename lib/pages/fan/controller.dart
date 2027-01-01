import 'package:PiliPlus/http/fan.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models_new/follow/data.dart';
import 'package:PiliPlus/pages/follow_type/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class FansController extends FollowTypeController {
  FansController(this.showName);
  final bool showName;
  late final bool isOwner;

  @override
  void init() {
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    final ownerMid = Accounts.main.mid;
    final int? mid = safeToInt(args['mid']) ?? safeToInt(Get.parameters['mid']);
    this.mid = mid ?? ownerMid;
    isOwner = ownerMid == this.mid;
    if (showName && !isOwner) {
      final rawName = args['name'];
      final String? name = rawName is String ? rawName : rawName?.toString();
      this.name = RxnString(name);
      if (name == null) {
        queryUserName();
      }
    }
    queryData();
  }

  @override
  Future<LoadingState<FollowData>> customGetData() => FanHttp.fans(
    vmid: mid,
    pn: page,
    orderType: 'attention',
  );

  final Set<int> _removingMids = {};

  Future<void> onRemoveFan(int index, int mid) async {
    if (!_removingMids.add(mid)) return;
    try {
      final res = await VideoHttp.relationMod(
        mid: mid,
        act: 7,
        reSrc: 11,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        if (total.value > 0) {
          total.value--;
        }
        final list = loadingState.value.dataOrNull;
        if (list != null) {
          if (index >= 0 && index < list.length && list[index].mid == mid) {
            list.removeAt(index);
          } else {
            list.removeWhere((item) => item.mid == mid);
          }
          loadingState.refresh();
        }
        SmartDialog.showToast('移除成功');
      } else {
        res.toast();
      }
    } finally {
      _removingMids.remove(mid);
    }
  }
}
