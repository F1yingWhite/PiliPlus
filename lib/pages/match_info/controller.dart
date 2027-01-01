import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/match.dart';
import 'package:PiliPlus/models_new/match/match_info/contest.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/dyn/common_dyn_controller.dart';
import 'package:get/get.dart';

class MatchInfoController extends CommonDynController with CommonReloadMixin {
  @override
  final int oid = int.tryParse(Get.parameters['cid'] ?? '') ?? 0;
  @override
  final int replyType = 27;

  @override
  dynamic get sourceId => oid.toString();

  final Rx<LoadingState<MatchContest?>> infoState =
      LoadingState<MatchContest?>.loading().obs;

  @override
  void onInit() {
    super.onInit();
    getMatchInfo();
  }

  bool _isFetchingInfo = false;

  Future<void> getMatchInfo() async {
    if (oid == 0) {
      const err = Error('参数错误');
      infoState.value = err;
      if (loadingState.value is! Success) {
        loadingState.value = err;
      }
      return;
    }
    if (_isFetchingInfo) return;
    _isFetchingInfo = true;
    try {
      if (infoState.value is Error) {
        infoState.value = LoadingState.loading();
      }
      if (loadingState.value is Error) {
        loadingState.value = LoadingState.loading();
      }
      final res = await MatchHttp.matchInfo(oid);
      if (isClosed) return;
      infoState.value = res;
      if (res.isSuccess) {
        await queryData();
      } else if (res case Error()) {
        if (loadingState.value is! Success) {
          loadingState.value = res;
        }
      }
    } finally {
      _isFetchingInfo = false;
    }
  }

  @override
  Future<void> onRefresh() {
    if (infoState.value is! Success) {
      return getMatchInfo();
    }
    return super.onRefresh();
  }
}
