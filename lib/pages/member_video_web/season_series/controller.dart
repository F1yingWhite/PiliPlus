import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/models/common/member/archive_sort_type_app.dart';
import 'package:PiliPlus/models/common/member/web_ss_type.dart';
import 'package:PiliPlus/models_new/member/season_web/archive.dart';
import 'package:PiliPlus/models_new/member/season_web/data.dart';
import 'package:PiliPlus/pages/member_video_web/base/controller.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:get/get.dart';

class MemberSSWebCtr
    extends BaseVideoWebCtr<SeasonWebData, SeasonArchive, ArchiveSortTypeApp> {
  @override
  final Rx<ArchiveSortTypeApp> order = Rx(.desc);
  WebSsType? _type;
  late final int _id;

  @override
  void onInit() {
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    final rawType = args['type'];
    _type = rawType is WebSsType ? rawType : null;
    _id = safeToInt(args['id']) ?? 0;
    super.onInit();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (_type == null || _id <= 0 || mid <= 0) {
      loadingState.value = const Error('合集参数无效');
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  @override
  List<SeasonArchive>? getDataList(SeasonWebData response) {
    return response.archives;
  }

  @override
  bool customHandleResponse(
    bool isRefresh,
    Success<SeasonWebData> response,
  ) {
    if (isRefresh) {
      final data = response.response;
      if (data.page?.total case final total?) {
        count = total;
        totalPage = (total / ps).ceil();
      }
    }
    return false;
  }

  @override
  Future<LoadingState<SeasonWebData>> customGetData() {
    final type = _type;
    if (type == null || _id <= 0 || mid <= 0) {
      return Future.syncValue(const Error('合集参数无效'));
    }
    return MemberHttp.seasonSeriesWeb(
      type: type,
      mid: mid,
      id: _id,
      ps: ps,
      pn: page,
      sort: order.value,
    );
  }
}
