import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show SearchItemReply, SearchItem, SearchItemType;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/reply/reply_search_type.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/video/reply_search_item/controller.dart';

class ReplySearchChildController
    extends CommonListController<SearchItemReply, SearchItem> {
  ReplySearchChildController(this.controller, this.searchType);

  final ReplySearchController controller;
  final ReplySearchType searchType;

  String _submittedKeyword = '';
  int _nextCursor = 1;
  final Set<int> _seenCursors = {1};

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    _submittedKeyword = controller.editingController.value.text;
    _nextCursor = 1;
    _seenCursors
      ..clear()
      ..add(1);
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    _submittedKeyword = controller.editingController.value.text;
    _nextCursor = 1;
    _seenCursors
      ..clear()
      ..add(1);
    return super.onReload();
  }

  @override
  List<SearchItem>? getDataList(SearchItemReply response) {
    final next = response.cursor.next_2.toInt();
    if (!response.cursor.hasNext) {
      isEnd = true;
    } else if (next == 0) {
      _nextCursor = page + 1;
      _seenCursors.add(_nextCursor);
    } else if (next == _nextCursor || !_seenCursors.add(next)) {
      isEnd = true;
    } else {
      _nextCursor = next;
    }
    return response.items;
  }

  @override
  Future<LoadingState<SearchItemReply>> customGetData() {
    return ReplyGrpc.searchItem(
      page: _nextCursor,
      itemType: searchType == ReplySearchType.video
          ? SearchItemType.VIDEO
          : SearchItemType.ARTICLE,
      oid: controller.oid,
      type: controller.type,
      keyword: _submittedKeyword,
    );
  }
}
