import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/space/space_fav/data.dart';
import 'package:PiliPlus/models_new/space/space_fav/list.dart';
import 'package:PiliPlus/pages/common/common_data_controller.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class MemberFavoriteCtr
    extends CommonDataController<List<SpaceFavData>?, List<SpaceFavData>?> {
  MemberFavoriteCtr({
    required this.mid,
  });

  final int mid;

  late int favPage = 2;
  bool _favExpand = true;
  bool _isLoadingFav = false;
  final RxBool favEnd = true.obs;
  final Rx<SpaceFavData> favState = SpaceFavData().obs;

  late int subPage = 2;
  bool _subExpand = true;
  bool _isLoadingSub = false;
  bool hasSub = false;
  final RxBool subEnd = true.obs;
  final Rx<SpaceFavData> subState = SpaceFavData().obs;

  bool isExpand(bool isFav) {
    return isFav ? _favExpand : _subExpand;
  }

  void setExpand(bool isFav) {
    if (isFav) {
      flag = _favExpand;
      _favExpand = !_favExpand;
    } else {
      _subExpand = !_subExpand;
    }
  }

  bool flag = false;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  int _refreshGen = 0;

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    _refreshGen++;
    favPage = 2;
    subPage = 2;
    return super.onRefresh();
  }

  @override
  bool customHandleResponse(
    bool isRefresh,
    Success<List<SpaceFavData>?> response,
  ) {
    final res = response.response;
    if (res != null && res.isNotEmpty) {
      final fav = res.first;
      favState.value = fav;
      favEnd.value =
          (fav.mediaListResponse?.count ?? -1) <=
          (fav.mediaListResponse?.list?.length ?? -1);
      if (res.length > 1) {
        final sub = res[1];
        hasSub = true;
        subState.value = sub;
        subEnd.value =
            (sub.mediaListResponse?.count ?? -1) <=
            (sub.mediaListResponse?.list?.length ?? -1);
      } else {
        hasSub = false;
        subState.value = SpaceFavData();
        subEnd.value = true;
      }
    } else {
      hasSub = false;
      favState.value = SpaceFavData();
      favEnd.value = true;
      subState.value = SpaceFavData();
      subEnd.value = true;
    }
    loadingState.value = response;
    return true;
  }

  Future<void> userFavFolder() async {
    if (_isLoadingFav) return;
    _isLoadingFav = true;
    final gen = _refreshGen;
    try {
      final res = await Request().get(
        Api.userFavFolder,
        queryParameters: {
          'pn': favPage,
          'ps': 20,
          'up_mid': mid,
        },
      );
      if (isClosed || gen != _refreshGen) return;
      final resData = res.data;
      if (resData is Map && resData['code'] == 0) {
        favPage++;
        final data = resData['data'];
        if (data is Map) {
          favEnd.value = data['has_more'] == false;
          final list = (data['list'] as List<dynamic>?)
              ?.map((item) => SpaceFavItemModel.fromJson(item))
              .toList();
          if (list != null && list.isNotEmpty) {
            favState.value.mediaListResponse?.list?.addAll(list);
            favState.refresh();
          } else {
            favEnd.value = true;
          }
        } else {
          favEnd.value = true;
        }
      } else {
        final msg = resData is Map ? resData['message']?.toString() : null;
        SmartDialog.showToast(msg ?? '加载失败');
      }
    } catch (e) {
      if (gen == _refreshGen) {
        SmartDialog.showToast(e.toString());
      }
    } finally {
      _isLoadingFav = false;
    }
  }

  Future<void> userSubFolder() async {
    if (_isLoadingSub) return;
    _isLoadingSub = true;
    final gen = _refreshGen;
    try {
      final res = await Request().get(
        Api.userSubFolder,
        queryParameters: {
          'up_mid': mid,
          'ps': 20,
          'pn': subPage,
          'platform': 'web',
        },
      );
      if (isClosed || gen != _refreshGen) return;
      final resData = res.data;
      if (resData is Map && resData['code'] == 0) {
        subPage++;
        final data = resData['data'];
        if (data is Map) {
          subEnd.value = data['has_more'] == false;
          final list = (data['list'] as List<dynamic>?)
              ?.map((item) => SpaceFavItemModel.fromJson(item))
              .toList();
          if (list != null && list.isNotEmpty) {
            subState.value.mediaListResponse?.list?.addAll(list);
            subState.refresh();
          } else {
            subEnd.value = true;
          }
        } else {
          subEnd.value = true;
        }
      } else {
        final msg = resData is Map ? resData['message']?.toString() : null;
        SmartDialog.showToast(msg ?? '加载失败');
      }
    } catch (e) {
      if (gen == _refreshGen) {
        SmartDialog.showToast(e.toString());
      }
    } finally {
      _isLoadingSub = false;
    }
  }

  @override
  Future<LoadingState<List<SpaceFavData>?>> customGetData() =>
      FavHttp.spaceFav(mid: mid);
}
