import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models_new/popular/popular_series_list/list.dart';
import 'package:PiliPlus/models_new/popular/popular_series_one/config.dart';
import 'package:PiliPlus/models_new/popular/popular_series_one/data.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:get/get.dart';

class PopularSeriesController
    extends CommonListController<PopularSeriesOneData, HotVideoItemModel>
    with CommonReloadMixin {
  int number = 0;
  bool _isLoadingSeries = false;

  final config = Rxn<PopularSeriesConfig>();
  String? reminder;
  List<PopularSeriesListItem>? seriesList;

  @override
  void onInit() {
    super.onInit();
    _getSeriesList();
  }

  Future<void> _getSeriesList() async {
    if (_isLoadingSeries) return;
    _isLoadingSeries = true;
    try {
      final res = await VideoHttp.popularSeriesList();
      if (isClosed) return;
      if (res case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          final firstNumber = response.first.number;
          if (firstNumber != null) {
            number = firstNumber;
            seriesList = response;
            await queryData();
            return;
          }
        }
        loadingState.value = const Success(null);
      } else {
        loadingState.value = res as Error;
      }
    } finally {
      _isLoadingSeries = false;
    }
  }

  @override
  List<HotVideoItemModel>? getDataList(PopularSeriesOneData response) {
    config.value = response.config;
    reminder = response.reminder;
    return response.list;
  }

  @override
  Future<LoadingState<PopularSeriesOneData>> customGetData() =>
      VideoHttp.popularSeriesOne(number: number);

  @override
  Future<void> onRefresh() {
    if (seriesList.isNullOrEmpty) {
      return _getSeriesList();
    }
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    if (seriesList.isNullOrEmpty) {
      loadingState.value = LoadingState.loading();
      return _getSeriesList();
    }
    return super.onReload();
  }
}
