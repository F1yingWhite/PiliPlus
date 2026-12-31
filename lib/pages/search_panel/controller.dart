import 'dart:async' show StreamSubscription, Timer;

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/common/search/article_search_type.dart';
import 'package:PiliPlus/models/common/search/search_type.dart';
import 'package:PiliPlus/models/common/search/user_search_type.dart';
import 'package:PiliPlus/models/common/search/video_search_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/search_result/controller.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class SearchPanelController<R extends SearchNumData<T>, T>
    extends CommonListController<R, T> {
  SearchPanelController({
    required this.keyword,
    required this.searchType,
    required this.tag,
  });
  final String tag;
  final String keyword;
  final SearchType searchType;
  SearchType get searchType_ => searchType;

  // sort
  // common
  String order = '';

  // video
  VideoDurationType? videoDurationType; // int duration
  VideoZoneType? videoZoneType; // int? tids;
  int? pubBegin;
  int? pubEnd;

  // user
  Rx<UserOrderType>? userOrderType;
  Rx<UserType>? userType;

  // article
  Rx<ArticleZoneType>? articleZoneType; // int? categoryId;

  SearchResultController? searchResultController;

  CancelToken? _cancelToken;
  int _requestGen = 0;
  int _sortGen = 0;
  bool _isSortLoading = false;

  void _cancelActiveRequest() {
    _cancelToken?.cancel();
    _cancelToken = null;
    _requestGen++;
    isLoading = false;
  }

  void onSortSearch({
    bool getBack = true,
    String? label,
  }) {
    if (getBack) Get.back();
    SmartDialog.dismiss();
    if (label != null) {
      SmartDialog.showToast("「$label」的筛选结果");
    }
    _cancelActiveRequest();
    final sortGen = ++_sortGen;
    _isSortLoading = true;
    SmartDialog.showLoading(msg: 'loading');
    onReload().whenComplete(() {
      if (sortGen == _sortGen && _isSortLoading) {
        _isSortLoading = false;
        SmartDialog.dismiss(status: SmartStatus.loading);
      }
    });
  }

  StreamSubscription? _listener;

  void cancelListener() {
    _listener?.cancel();
    _listener = null;
  }

  @override
  void onInit() {
    super.onInit();
    try {
      searchResultController = Get.find<SearchResultController>(tag: tag);
      _listener = searchResultController!.toTopIndex.listen((index) {
        if (index == searchType.index) {
          scrollController.animToTop();
        }
      });
    } catch (_) {}
    queryData();
  }

  @override
  List<T>? getDataList(R response) {
    return response.list;
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<R> response) {
    if (isRefresh) {
      final counts = searchResultController?.count;
      if (counts != null && searchType.index < counts.length) {
        counts[searchType.index] = response.response.numResults ?? 0;
      }
    }
    return false;
  }

  String? gaiaVtoken;

  Timer? _timer;
  void _stopTimer() {
    if (_timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (isLoading || (!isRefresh && isEnd)) return;
    final gen = _requestGen;
    final token = CancelToken();
    _cancelToken = token;
    isLoading = true;
    try {
      final LoadingState<R> res = await customGetData();
      if (isClosed || gen != _requestGen) {
        return;
      }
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
            }
          }
        }
        page++;
      } else {
        if (isRefresh && !handleError(res is Error ? res.errMsg : null)) {
          loadingState.value = res as Error;
        }
      }
    } finally {
      if (gen == _requestGen) {
        if (identical(_cancelToken, token)) {
          _cancelToken = null;
        }
        isLoading = false;
      }
    }
  }

  @override
  Future<LoadingState<R>> customGetData() => SearchHttp.searchByType<R>(
    searchType: searchType_,
    keyword: keyword,
    page: page,
    order: order,
    duration: videoDurationType?.index,
    tids: videoZoneType?.tids,
    orderSort: userOrderType?.value.orderSort,
    userType: userType?.value.index,
    categoryId: articleZoneType?.value.categoryId,
    pubBegin: pubBegin,
    pubEnd: pubEnd,
    gaiaVtoken: gaiaVtoken,
    onSuccess: _onSuccess,
    cancelToken: _cancelToken,
  );

  void _onSuccess(String gaiaVtoken) {
    if (isClosed) return;
    _stopTimer();
    this.gaiaVtoken = gaiaVtoken;
    SmartDialog.showLoading(onDismiss: _stopTimer);
    _timer = Timer(const Duration(milliseconds: 500), _onRequery);
  }

  void _onRequery() {
    _stopTimer();
    SmartDialog.dismiss(status: .loading);
    if (!isClosed) queryData(page == 1);
  }

  @override
  Future<void> onRefresh() {
    _cancelActiveRequest();
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    scrollController.jumpToTop();
    _cancelActiveRequest();
    return super.onReload();
  }

  @override
  void onClose() {
    cancelListener();
    final hasTimer = _timer != null;
    _stopTimer();
    if (hasTimer || _isSortLoading) {
      _isSortLoading = false;
      _sortGen++;
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
    _cancelActiveRequest();
    super.onClose();
  }
}
