import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/fav_order_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/data.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/common/search/common_search_controller.dart';
import 'package:PiliPlus/pages/fav_detail/controller.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class FavSearchController
    extends CommonSearchController<FavDetailData, FavDetailItemModel>
    with
        CommonMultiSelectMixin<FavDetailItemModel>,
        DeleteItemMixin,
        BaseFavController {
  late int type;
  @override
  late int mediaId;
  @override
  late bool isOwner;
  late dynamic count;
  late dynamic title;

  @override
  void onInit() {
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    type = safeToInt(args['type']) ?? 0;
    mediaId =
        safeToInt(args['mediaId']) ?? safeToInt(Get.parameters['mediaId']) ?? 0;
    isOwner = args['isOwner'] == true;
    count = args['count'];
    title = args['title'];
    super.onInit();
  }

  final Rx<FavOrderType> order = FavOrderType.mtime.obs;

  @override
  Future<LoadingState<FavDetailData>> customGetData() =>
      FavHttp.userFavFolderDetail(
        pn: page,
        ps: 20,
        mediaId: mediaId,
        keyword: submittedKeyword,
        type: type,
        order: order.value,
      );

  @override
  List<FavDetailItemModel>? getDataList(FavDetailData response) {
    if (response.hasMore == false) {
      isEnd = true;
    }
    return response.medias;
  }

  @override
  // TODO: dimension
  void onViewFav(FavDetailItemModel item, int? index) {
    final cid = item.ugc?.firstCid;
    if (cid == null) {
      SmartDialog.showToast('视频已失效');
      return;
    }
    PageUtils.toVideoPage(
      bvid: item.bvid,
      cid: cid,
      cover: item.cover,
      title: item.title,
      dimension: null,
      extraArguments: {
        'sourceType': SourceType.fav,
        'mediaId': mediaId,
        'oid': item.id,
        'favTitle': title,
        'count': count,
        'desc': true,
        'isContinuePlaying': true,
      },
    );
  }
}
