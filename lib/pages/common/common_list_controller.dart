import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:get/get.dart';

abstract class CommonListController<R, T> extends CommonController<R, T> {
  int page = 1;
  bool isEnd = false;
  bool get endIfNullOrEmpty => true;
  bool get hasFooter => false;
  int _requestGen = 0;
  int get requestGen => _requestGen;
  final RxBool loadMoreError = false.obs;

  @override
  Rx<LoadingState<List<T>?>> loadingState =
      LoadingState<List<T>?>.loading().obs;

  void handleListResponse(List<T> dataList) {}

  List<T>? getDataList(R response) {
    return response as List<T>?;
  }

  void checkIsEnd(int length) {}

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (isLoading || (!isRefresh && isEnd)) return;
    isLoading = true;
    if (loadMoreError.rawValue) {
      loadMoreError.value = false;
    }
    final gen = _requestGen;
    try {
      final LoadingState<R> res = await customGetData();
      if (isClosed || gen != _requestGen) return;
      if (res case Success(:final response)) {
        if (!customHandleResponse(isRefresh, res)) {
          final dataList = getDataList(response);
          if (dataList == null || dataList.isEmpty) {
            if (endIfNullOrEmpty) isEnd = true;
            if (isRefresh) {
              loadingState.value = Success(dataList);
            } else if (hasFooter) {
              loadingState.refresh();
            }
            return;
          }
          handleListResponse(dataList);
          if (isRefresh) {
            checkIsEnd(dataList.length);
            loadingState.value = Success(dataList);
          } else if (loadingState.value case Success(:final response)) {
            if (response != null) {
              response.addAll(dataList);
              checkIsEnd(response.length);
              loadingState.refresh();
            } else {
              checkIsEnd(dataList.length);
              loadingState.value = Success(dataList);
            }
          }
        }
        page++;
      } else {
        if (isRefresh) {
          if (!handleError(res is Error ? res.errMsg : null)) {
            loadingState.value = res as Error;
          }
        } else if (res is Error) {
          loadMoreError.value = true;
        }
      }
    } finally {
      if (gen == _requestGen) {
        isLoading = false;
      }
    }
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    page = 1;
    isEnd = false;
    if (loadMoreError.rawValue) {
      loadMoreError.value = false;
    }
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    _requestGen++;
    isLoading = false;
    if (loadMoreError.rawValue) {
      loadMoreError.value = false;
    }
    loadingState.value = LoadingState<List<T>?>.loading();
    return super.onReload();
  }
}
