import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_reserve_info/data.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/get.dart';

class CreateReserveController extends GetxController {
  CreateReserveController(this.sid);
  final int? sid;
  final RxInt subType = 0.obs;
  String key = Utils.generateRandomString(6);
  final RxString title = ''.obs;
  final now = DateTime.now();
  late final Rx<DateTime> date;
  late final end = now.copyWith(day: now.day + 90);
  final RxBool canCreate = false.obs;
  bool _isSubmitting = false;

  @override
  void onInit() {
    super.onInit();
    date = DateTime(now.year, now.month, now.day + 1, 20, 0).obs;
    if (sid != null) {
      queryData();
    }
  }

  void updateCanCreate() {
    canCreate.value = title.value.trim().isNotEmpty;
  }

  Future<void> queryData() async {
    final res = await DynamicsHttp.reserveInfo(sid: sid);
    if (isClosed) return;
    if (res case Success(:final response)) {
      key = Utils.generateRandomString(6);
      title.value = response.title ?? '';
      if (response.livePlanStartTime case final startTime?) {
        date.value = DateTime.fromMillisecondsSinceEpoch(
          startTime * 1000,
        );
      }
      updateCanCreate();
    } else {
      res.toast();
    }
  }

  Future<void> onCreate() async {
    if (_isSubmitting) return;
    _isSubmitting = true;
    try {
      final livePlanStartTime = date.value.millisecondsSinceEpoch ~/ 1000;
      final sid = this.sid;
      final res = sid == null
          ? await DynamicsHttp.createReserve(
              title: title.value,
              subType: subType.value,
              livePlanStartTime: livePlanStartTime,
            )
          : await DynamicsHttp.updateReserve(
              sid: sid,
              subType: subType.value,
              title: title.value,
              livePlanStartTime: livePlanStartTime,
            );
      if (isClosed) return;
      if (res case Success(:final response)) {
        Get.back(
          result: ReserveInfoData(
            id: response,
            title: title.value,
            livePlanStartTime: livePlanStartTime,
          ),
        );
      } else {
        res.toast();
      }
    } finally {
      _isSubmitting = false;
    }
  }
}
