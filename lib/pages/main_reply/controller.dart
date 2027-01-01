import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show MainListReply;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:PiliPlus/pages/common/reply/reply_controller.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:get/get.dart';

class MainReplyController extends ReplyController<MainListReply>
    with BaseReplyFoldMixin<MainListReply>, ReplyFoldMixin, CommonReloadMixin {
  @override
  late final int oid;
  @override
  late final int replyType;

  @override
  int get sourceId => oid;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    oid = safeToInt(args['oid']) ?? safeToInt(Get.parameters['oid']) ?? 0;
    replyType =
        safeToInt(args['replyType']) ??
        safeToInt(Get.parameters['replyType']) ??
        0;
    if (oid <= 0 || replyType <= 0) {
      loadingState.value = const Error('评论参数无效');
      return;
    }

    queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (oid <= 0 || replyType <= 0) {
      loadingState.value = const Error('评论参数无效');
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  @override
  Future<LoadingState<MainListReply>> customGetData() => ReplyGrpc.mainList(
    type: replyType,
    oid: oid,
    mode: mode,
    offset: nextOffset,
  );
}
