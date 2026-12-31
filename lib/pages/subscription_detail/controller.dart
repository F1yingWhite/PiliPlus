import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/sub/sub/list.dart';
import 'package:PiliPlus/models_new/sub/sub_detail/data.dart';
import 'package:PiliPlus/models_new/sub/sub_detail/media.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/common/page_order/page_order_mixin.dart';
import 'package:get/get.dart';

class SubDetailController
    extends CommonListController<SubDetailData, SubDetailItemModel>
    with PageOrderMixin {
  int id = 0;
  String? heroTag;
  final Rxn<SubItemModel> subInfo = Rxn<SubItemModel>();

  @override
  int get count => subInfo.value?.mediaCount ?? 0;

  @override
  int get ps => _ps;
  static const _ps = 20;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is! Map || args['id'] == null) {
      loadingState.value = const Error('参数错误');
      return;
    }
    final rawId = args['id'];
    if (rawId is! int) {
      loadingState.value = const Error('参数错误');
      return;
    }
    id = rawId;
    subInfo.value = args['subInfo'] as SubItemModel?;
    heroTag = args['heroTag'] as String?;

    if (count != 0) {
      updatePageOrderOnly(true);
      page = 1;
    }
    queryData();
  }

  @override
  List<SubDetailItemModel>? getDataList(SubDetailData response) {
    final info = response.info;
    if (info != null) {
      final prev = subInfo.value;
      if (prev == null ||
          prev.title != info.title ||
          prev.cover != info.cover ||
          prev.mediaCount != info.mediaCount ||
          prev.viewCount != info.viewCount ||
          prev.cntInfo?.play != info.cntInfo?.play) {
        subInfo.value = info;
      }
    }
    return response.medias;
  }

  @override
  void checkIsEnd(int length) {
    if (pageDesc) {
      if (page == 1) isEnd = true;
    } else {
      final count = subInfo.value?.mediaCount;
      if (count != null && length >= count) {
        isEnd = true;
      }
    }
  }

  @override
  Future<LoadingState<SubDetailData>> customGetData() => FavHttp.favSeasonList(
    id: id,
    ps: _ps,
    pn: page,
    pageDesc: pageDesc,
  );
}
