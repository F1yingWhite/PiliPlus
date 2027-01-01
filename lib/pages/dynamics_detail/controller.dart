import 'dart:async';

import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_mention/item.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/dyn/common_dyn_controller.dart';
import 'package:PiliPlus/pages/common/reply/reply_controller.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class DynamicDetailController extends CommonDynController
    with
        CommonReloadMixin,
        GetSingleTickerProviderStateMixin,
        ReplyLocateMixin,
        MainReplyLocateMixin,
        DynReplyLocateMixin {
  DynamicDetailController({super.count});

  @override
  int oid = 0;
  @override
  int replyType = 0;
  DynamicItemModel? dynItem;
  Timer? _reloadTimer;
  @override
  MentionItem? get mentionItem => dynItem?.modules.moduleAuthor?.mentionItem;

  @override
  dynamic get sourceId => replyType == 1 ? IdUtils.av2bv(oid) : oid;

  @override
  void onInit() {
    super.onInit();
    final rawArgs = Get.arguments;
    final rawItem = args['item'] ?? (rawArgs is Map ? rawArgs['item'] : null);
    if (rawItem is! DynamicItemModel) {
      loadingState.value = const Error('动态参数无效');
      return;
    }
    dynItem = rawItem;
    final commentType = rawItem.basic?.commentType;
    final commentIdStr = rawItem.basic?.commentIdStr;
    if (commentType != null &&
        commentType != 0 &&
        commentIdStr != null &&
        commentIdStr.isNotEmpty) {
      _init(commentIdStr, commentType);
    } else {
      DynamicsHttp.dynamicDetail(id: rawItem.idStr).then((res) {
        if (isClosed) return;
        if (res case Success(:final response)) {
          final cIdStr = response.basic?.commentIdStr;
          final cType = response.basic?.commentType;
          if (cIdStr != null &&
              cIdStr.isNotEmpty &&
              cType != null &&
              cType != 0) {
            _init(cIdStr, cType);
          } else {
            loadingState.value = const Error('获取评论信息失败');
          }
        } else {
          res.toast();
          loadingState.value = res is Error ? res : const Error('获取评论信息失败');
        }
      });
    }
  }

  void _init(String commentIdStr, int commentType) {
    final parsedOid = int.tryParse(commentIdStr);
    if (parsedOid == null || parsedOid == 0 || commentType == 0) {
      loadingState.value = const Error('无效的评论ID');
      return;
    }
    oid = parsedOid;
    replyType = commentType;
    queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (oid == 0 || replyType == 0) return Future.syncValue(null);
    return super.queryData(isRefresh);
  }

  @override
  Future<void> onRefresh() {
    if (oid == 0 || replyType == 0) return Future.syncValue(null);
    return super.onRefresh();
  }

  Future<LoadingState> onSetPubSetting(bool isPrivate, Object dynId) async {
    final res = await DynamicsHttp.dynPrivatePubSetting(
      dynId: dynId,
      action: isPrivate ? 'public_pub' : 'private_pub',
    );
    if (isClosed) return res;
    if (res.isSuccess) {
      dynItem?.modules.moduleAuthor?.badgeText = isPrivate ? null : '仅自己可见';
      SmartDialog.showToast('设置成功');
    } else {
      res.toast();
    }
    return res;
  }

  Future<void> onSetReplySubject(int action) async {
    final res = await ReplyHttp.replySubjectModify(
      oid: oid,
      type: replyType,
      action: action,
    );
    if (isClosed) return;
    if (res.isSuccess) {
      _reloadTimer?.cancel();
      _reloadTimer = Timer(const Duration(milliseconds: 500), () {
        if (!isClosed) {
          onReload();
        }
      });
    }
  }

  @override
  void onClose() {
    _reloadTimer?.cancel();
    _reloadTimer = null;
    super.onClose();
  }
}
