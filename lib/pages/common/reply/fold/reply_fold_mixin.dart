import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show FoldCard, MainListReply, MixedCard, ReplyInfo;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/reply/reply_controller.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

mixin BaseReplyFoldMixin<R> on ReplyController<R> {
  FoldCard? foldCard;

  void getFoldCard(List<MixedCard> mixedCards) {
    if (mixedCards.isNotEmpty) {
      foldCard = mixedCards.firstWhereOrNull((e) => e.type == .FOLD)?.fold;
    }
  }

  Future<void> loadFoldList({bool toast = true}) async {
    final card = foldCard;
    if (isLoading || card == null) return;
    isLoading = true;
    final gen = requestGen;
    try {
      final res = await ReplyGrpc.foldList(
        oid: oid,
        type: replyType,
        pagination: card.foldPagination,
      );
      if (isClosed || gen != requestGen) return;
      if (res case Success(:final response)) {
        foldCard = null;
        count.value += response.replies.length;
        if (loadingState.value case Success(response: final list)) {
          if (list != null) {
            list.addAll(response.replies);
            loadingState.refresh();
          } else {
            loadingState.value = Success(response.replies);
          }
        }
        if (toast && response.hasTitle()) {
          SmartDialog.showToast(response.title);
        }
      } else {
        res.toast();
      }
    } catch (e) {
      if (kDebugMode) rethrow;
      if (gen == requestGen) {
        SmartDialog.showToast(e.toString());
      }
    } finally {
      if (gen == requestGen) {
        isLoading = false;
      }
    }
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    foldCard = null;
    return super.onRefresh();
  }
}

mixin ReplyFoldMixin on BaseReplyFoldMixin<MainListReply> {
  @override
  List<ReplyInfo>? getDataList(MainListReply response) {
    getFoldCard(response.mixedCards);
    return response.replies;
  }
}
