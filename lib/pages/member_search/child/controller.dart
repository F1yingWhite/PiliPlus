import 'package:PiliPlus/grpc/bilibili/app/interfaces/v1.pb.dart'
    show SearchArchiveReply;
import 'package:PiliPlus/grpc/space.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/models/common/member/search_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/member_search/controller.dart';
import 'package:fixnum/fixnum.dart' show Int64;

class MemberSearchChildController extends CommonListController {
  MemberSearchChildController(this.controller, this.searchType);

  final MemberSearchController controller;
  final MemberSearchType searchType;

  // archive
  late final _ps = Int64(20);
  late final _midInt64 = Int64(int.tryParse(controller.mid) ?? 0);

  // dynamic
  String? offset;
  String _submittedKeyword = '';

  @override
  void checkIsEnd(int length) {
    final count = controller.counts[searchType.index];
    if (count != -1 && length >= count) {
      isEnd = true;
    }
  }

  @override
  List? getDataList(response) {
    switch (searchType) {
      case MemberSearchType.archive:
        SearchArchiveReply data = response;
        controller.counts[searchType.index] = data.total.toInt();
        return data.archives;
      case MemberSearchType.dynamic:
        DynamicsDataModel data = response;
        offset = data.offset;
        if (data.hasMore == false) {
          isEnd = true;
        }
        if (data.total != null) {
          controller.counts[searchType.index] = data.total!;
        } else if (page == 1) {
          controller.counts[searchType.index] = -1;
        }
        return data.items;
    }
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    offset = null;
    final text = controller.editingController.text;
    if (text.isNotEmpty) {
      _submittedKeyword = text;
    }
    return super.onRefresh();
  }

  @override
  Future<LoadingState> customGetData() {
    final keyword = _submittedKeyword.isNotEmpty
        ? _submittedKeyword
        : controller.editingController.text;
    return switch (searchType) {
      MemberSearchType.archive => SpaceGrpc.searchArchive(
        mid: _midInt64,
        pn: page,
        ps: _ps,
        keyword: keyword,
      ),
      MemberSearchType.dynamic => MemberHttp.dynSearch(
        mid: controller.mid,
        pn: page,
        offset: offset ?? '',
        keyword: keyword,
      ),
    };
  }
}
