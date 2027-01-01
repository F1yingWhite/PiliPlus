import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:get/get.dart';

const int ps = 30;

abstract class BaseVideoWebCtr<R, T, V> extends CommonListController<R, T>
    with CommonReloadMixin {
  static int _parseMid() {
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    return safeToInt(args['mid']) ?? safeToInt(Get.parameters['mid']) ?? 0;
  }

  final int mid = _parseMid();

  int? totalPage;
  int? count;
  Rx<V> get order;

  @override
  void onInit() {
    super.onInit();
    if (mid <= 0) {
      loadingState.value = const Error('用户参数无效');
      return;
    }
    queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (mid <= 0) {
      loadingState.value = const Error('用户参数无效');
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  @override
  void checkIsEnd(int length) {
    if (totalPage != null && page >= totalPage!) {
      isEnd = true;
    } else if (count != null && length >= count!) {
      isEnd = true;
    }
  }

  void queryBySort(V value) {
    if (isLoading) return;
    order.value = value;
    onReload();
  }

  void jumpToPage(int page) {
    if (isLoading) return;
    isEnd = false;
    reload = true;
    this.page = page;
    loadingState.value = LoadingState.loading();
    queryData();
  }
}
