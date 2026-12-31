import 'dart:async';

import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/dialog/report_member.dart';
import 'package:PiliPlus/grpc/bilibili/app/im/v1.pb.dart';
import 'package:PiliPlus/grpc/im.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models_new/msg/im_user_infos/datum.dart';
import 'package:PiliPlus/models_new/msg/msg_dnd/uid_setting.dart';
import 'package:PiliPlus/models_new/msg/session_ss/data.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart' show Text;
import 'package:get/get.dart';

class WhisperLinkSettingController extends GetxController {
  WhisperLinkSettingController({
    required this.talkerUid,
  });

  final int talkerUid;
  RxBool isPinned = false.obs;
  late final sessionId = SessionId(
    privateId: PrivateId(talkerUid: Int64(talkerUid)),
  );

  @override
  void onInit() {
    super.onInit();
    getUserInfo();
    getSessionSs();
    getMsgDnd();
    getIsPinned();
  }

  final Rx<LoadingState<List<ImUserInfosData>?>> userState =
      LoadingState<List<ImUserInfosData>?>.loading().obs;
  final Rx<LoadingState<SessionSsData>> sessionSs =
      LoadingState<SessionSsData>.loading().obs;
  final Rx<LoadingState<List<UidSetting>?>> msgDnd =
      LoadingState<List<UidSetting>?>.loading().obs;

  Future<void> getUserInfo() async {
    final res = await MsgHttp.imUserInfos(uids: talkerUid.toString());
    if (isClosed) return;
    userState.value = res;
  }

  Future<void> getSessionSs() async {
    final res = await MsgHttp.getSessionSs(talkerUid: talkerUid);
    if (isClosed) return;
    sessionSs.value = res;
  }

  Future<void> getMsgDnd() async {
    final res = await MsgHttp.getMsgDnd(uidsStr: talkerUid);
    if (isClosed) return;
    msgDnd.value = res;
  }

  Future<void> getIsPinned() async {
    final res = await ImGrpc.sessionUpdate(sessionId: sessionId);
    if (isClosed) return;
    if (res case Success(:final response)) {
      isPinned.value = response.session.isPinned;
    }
  }

  void setPush(bool isPush) {
    if (isPush) {
      final ctx = Get.context;
      if (isClosed || ctx == null || !ctx.mounted) return;
      showConfirmDialog(
        context: ctx,
        title: const Text('确认关闭内容推送吗？'),
        content: const Text('若关闭此开关，你将不再收到该账号的图文消息与稿件推送，但通知类消息不受影响'),
        onConfirm: () => _setPush(isPush),
      );
      return;
    }
    _setPush(isPush);
  }

  Future<void> _setPush(bool isPush) async {
    int setting = isPush ? 1 : 0;
    final res = await MsgHttp.setPushSs(
      setting: setting,
      talkerUid: talkerUid,
    );
    if (isClosed) return;
    if (res.isSuccess) {
      if (sessionSs.value case Success(:final response)) {
        response.pushSetting = setting;
        sessionSs.refresh();
      }
    } else {
      res.toast();
    }
  }

  Future<void> setPin() async {
    final res = isPinned.value
        ? await ImGrpc.unpinSession(sessionId: sessionId)
        : await ImGrpc.pinSession(sessionId: sessionId);
    if (isClosed) return;
    if (res.isSuccess) {
      isPinned.toggle();
    } else {
      res.toast();
    }
  }

  Future<void> setMute(bool isMuted) async {
    int setting = isMuted ? 0 : 1;
    final res = await MsgHttp.setMsgDnd(
      uid: Accounts.main.mid,
      setting: setting,
      dndUid: talkerUid,
    );
    if (isClosed) return;
    if (res.isSuccess) {
      final list = msgDnd.value.dataOrNull;
      if (list != null && list.isNotEmpty) {
        list.first.setting = setting;
        msgDnd.refresh();
      }
    } else {
      res.toast();
    }
  }

  Future<void> setBlock(bool isBlocked) async {
    if (isBlocked) {
      final res = await VideoHttp.relationMod(
        mid: talkerUid,
        act: 6,
        reSrc: 11,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        if (sessionSs.value case Success(:final response)) {
          response.followStatus = null;
          sessionSs.refresh();
        }
      } else {
        res.toast();
      }
    } else {
      final ctx = Get.context;
      if (isClosed || ctx == null || !ctx.mounted) return;
      showConfirmDialog(
        context: ctx,
        title: const Text('确认拉黑该用户'),
        content: const Text('加入黑名单后，将自动解除关注关系和对该用户的合集订阅关系，禁止该用户与我互动或查看我的空间'),
        onConfirm: () async {
          final res = await VideoHttp.relationMod(
            mid: talkerUid,
            act: 5,
            reSrc: 11,
          );
          if (isClosed) return;
          if (res.isSuccess) {
            if (sessionSs.value case Success(:final response)) {
              response.followStatus = 128;
              sessionSs.refresh();
            }
          } else {
            res.toast();
          }
        },
      );
    }
  }

  void report() {
    final ctx = Get.context;
    if (isClosed || ctx == null || !ctx.mounted) return;
    showMemberReportDialog(
      ctx,
      name: userState.value.dataOrNull?.firstOrNull?.name,
      mid: talkerUid,
    );
  }
}
