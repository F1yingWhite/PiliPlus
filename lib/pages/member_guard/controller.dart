import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/models_new/member_guard/data.dart';
import 'package:PiliPlus/models_new/member_guard/guard_top_list.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/get_navigation.dart';

class MemberGuardController
    extends CommonListController<MemberGuardData, GuardItem> {
  static int _parseRuid() {
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    return safeToInt(args['ruid']) ?? safeToInt(Get.parameters['ruid']) ?? 0;
  }

  final int ruid = _parseRuid();

  List<GuardItem> tops = const [];

  @override
  void onInit() {
    super.onInit();
    if (ruid <= 0) {
      loadingState.value = const Error('舰队参数无效');
      return;
    }
    queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (ruid <= 0) {
      loadingState.value = const Error('舰队参数无效');
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  @override
  List<GuardItem>? getDataList(MemberGuardData response) {
    return response.guardTopList;
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<MemberGuardData> response) {
    if (response.response.hasMore != 1) {
      isEnd = true;
    }
    if (isRefresh) {
      final list = response.response.guardTopList;
      tops = list.take(3).toList();
      if (list.length > 3) {
        list.removeRange(0, 3);
      } else {
        list.clear();
      }
    }
    return false;
  }

  @override
  Future<LoadingState<MemberGuardData>> customGetData() =>
      MemberHttp.memberGuard(ruid: ruid, page: page);
}
