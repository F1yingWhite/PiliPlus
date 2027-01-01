import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/models_new/msg/msg_like_detail/card.dart';
import 'package:PiliPlus/models_new/msg/msg_like_detail/data.dart';
import 'package:PiliPlus/models_new/msg/msg_like_detail/item.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:get/get.dart';

class LikeDetailController
    extends CommonListController<MsgLikeDetailData, MsgLikeDetailItem> {
  late final String cardId;
  late final String? uri;
  late final int counts;

  int lastMid = 0;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is Map) {
      cardId = args['id']?.toString() ?? '';
      uri = args['uri'] is String ? args['uri'] as String : null;
      final rawCounts = args['counts'];
      counts = rawCounts is int ? rawCounts : 0;
    } else {
      cardId = '';
      uri = null;
      counts = 0;
    }
    if (cardId.isNotEmpty) {
      queryData();
    } else {
      loadingState.value = const Error('参数错误');
    }
  }

  MsgLikeDetailCard? card;

  @override
  List<MsgLikeDetailItem>? getDataList(MsgLikeDetailData response) {
    card = response.card;
    final items = response.items;
    if (items?.lastOrNull?.user?.mid case final mid?) {
      lastMid = mid;
    }
    return items;
  }

  @override
  void checkIsEnd(int length) {
    if (length >= counts) {
      isEnd = true;
    }
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    lastMid = 0;
    return super.onRefresh();
  }

  @override
  Future<LoadingState<MsgLikeDetailData>> customGetData() {
    if (cardId.isEmpty) {
      return Future.syncValue(const Error('参数错误'));
    }
    return MsgHttp.msgLikeDetail(cardId: cardId, pn: page, lastMid: lastMid);
  }
}
