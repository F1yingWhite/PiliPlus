import 'dart:async';
import 'dart:convert';

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/grpc/bilibili/im/interfaces/v1.pb.dart'
    show EmotionInfo, RspSessionMsg;
import 'package:PiliPlus/grpc/bilibili/im/type.pb.dart' show Msg, MsgType;
import 'package:PiliPlus/grpc/im.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:collection/collection.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class WhisperDetailController extends CommonListController<RspSessionMsg, Msg> {
  late final account = Accounts.main;

  late final Int64 talkerId;
  late final String name;
  late final String? face;
  late final int? mid;
  late final bool isLive;

  Int64? msgSeqno;
  int _requestGen = 0;

  //表情转换图片规则
  List<EmotionInfo>? eInfos;
  final Map<String, ({String url, double size})> emojiMap = {};
  RegExp? textRegex;

  void _rebuildEmojiCache(List<EmotionInfo> incoming) {
    var added = false;
    for (final e in incoming) {
      if (e.text.isEmpty) continue;
      if (!emojiMap.containsKey(e.text)) {
        emojiMap[e.text] = (
          url: e.hasGifUrl() ? e.gifUrl : e.url,
          size: e.size * 22.0,
        );
        added = true;
      }
    }
    if (added || textRegex == null) {
      final patterns = <String>[
        Constants.urlRegex.pattern,
        ...emojiMap.keys.map(RegExp.escape),
      ];
      textRegex = RegExp(patterns.join('|'));
    }
  }

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    final argsMap = args is Map ? args : const {};
    final rawId =
        (args is Map ? args['talkerId'] : null) ?? Get.parameters['talkerId'];
    final parsedId = safeToInt(rawId) ?? 0;
    talkerId = Int64(parsedId);
    name = argsMap['name']?.toString() ?? '';
    face = argsMap['face'] is String ? argsMap['face'] as String : null;
    mid = safeToInt(argsMap['mid']);
    isLive = argsMap['isLive'] == true;
    if (parsedId <= 0) {
      loadingState.value = const Error('会话参数无效');
      return;
    }
    queryData();
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<RspSessionMsg> response) {
    if (isRefresh) {
      eInfos?.clear();
      emojiMap.clear();
      textRegex = null;
    }
    final prevSeqno = isRefresh ? null : msgSeqno;
    List<Msg> msgs = response.response.messages;
    if (msgs.isNotEmpty) {
      final nextSeqno = msgs.last.msgSeqno;
      msgSeqno = nextSeqno;
      if (prevSeqno != null && nextSeqno >= prevSeqno) {
        isEnd = true;
      }

      if (isRefresh) {
        final newestMsg = msgs.first;
        if (msgs.length == 1 &&
            newestMsg.msgType == 18 &&
            newestMsg.msgSource == 18) {
          //{content: [{"text":"对方主动回复或关注你前，最多发送1条消息","color_day":"#9499A0","color_nig":"#9499A0"}]}
        } else {
          ackSessionMsg(newestMsg.msgSeqno);
        }
      }
      msgs.removeWhere((e) => e.msgType == MsgType.EN_MSG_TYPE_DRAW_BACK.value);
      if (response.response.eInfos.isNotEmpty) {
        (eInfos ??= <EmotionInfo>[]).addAll(response.response.eInfos);
        _rebuildEmojiCache(response.response.eInfos);
      }
    } else {
      isEnd = true;
    }
    return false;
  }

  // 消息标记已读
  Future<void> ackSessionMsg(Int64 msgSeqno) async {
    await ImGrpc.updateAck(
      ackSeqno: msgSeqno,
      talkerId: talkerId,
      sessionType: 1,
    );
  }

  late bool _isSending = false;
  Future<void> sendMsg({
    String? message,
    Map? picMsg,
    required VoidCallback onClearText,
    MsgType? msgType,
    int? index,
  }) async {
    // debug
    // if (loadingState.value case Success(:final response)) {
    //   final list = List.of(response ?? <Msg>[])
    //     ..insert(
    //       0,
    //       Msg.create()..mergeFromProto3Json({
    //         "senderUid": "${account.mid}",
    //         "receiverType": 1,
    //         "receiverId": "$mid",
    //         "msgType": msgType,
    //         "content": jsonEncode({"content": message}),
    //         "msgSeqno": "1",
    //         "timestamp": "${DateTime.now().millisecondsSinceEpoch ~/ 1000}",
    //         "atUids": ["0"],
    //         "msgKey": "2",
    //         "msgSource": msgType,
    //       }),
    //     );
    //   loadingState.value = Success(list);
    // }
    // onClearText();
    // scrollController.jumpToTop();
    // SmartDialog.showToast('发送成功');
    // return;
    assert((message != null) ^ (picMsg != null));
    if (_isSending) return;
    feedBack();
    if (!account.isLogin) {
      SmartDialog.showToast('请先登录');
      return;
    }
    final receiverId = mid;
    if (receiverId == null) return;
    _isSending = true;
    try {
      final res = await ImGrpc.sendMsg(
        senderUid: account.mid,
        receiverId: receiverId,
        content: msgType == .EN_MSG_TYPE_DRAW_BACK
            ? message!
            : jsonEncode(picMsg ?? {"content": message!}),
        msgType:
            msgType ?? (picMsg != null ? .EN_MSG_TYPE_PIC : .EN_MSG_TYPE_TEXT),
      );
      if (isClosed) return;
      if (res.isSuccess) {
        if (msgType == .EN_MSG_TYPE_DRAW_BACK) {
          if (loadingState.value case Success(response: final list?)) {
            final target = list.firstWhereOrNull(
              (e) => '${e.msgKey}' == message,
            );
            if (target != null) {
              target.msgStatus = 1;
              loadingState.refresh();
            }
          }
          SmartDialog.showToast('撤回成功');
        } else {
          if (isLoading) {
            _requestGen++;
            isLoading = false;
          }
          onRefresh();
          onClearText();
          SmartDialog.showToast('发送成功');
        }
      } else {
        res.toast();
      }
    } finally {
      _isSending = false;
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
  }

  @override
  bool get endIfNullOrEmpty => false;

  @override
  List<Msg>? getDataList(RspSessionMsg response) {
    if (response.hasMore == 0) {
      isEnd = true;
    }
    return response.messages;
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (talkerId <= Int64.ZERO) {
      loadingState.value = const Error('会话参数无效');
      return;
    }
    if (isLoading || (!isRefresh && isEnd)) return;
    isLoading = true;
    if (loadMoreError.rawValue) {
      loadMoreError.value = false;
    }
    final gen = _requestGen;
    try {
      final LoadingState<RspSessionMsg> res = await customGetData();
      if (isClosed || gen != _requestGen) return;
      if (res case Success(:final response)) {
        if (!customHandleResponse(isRefresh, res)) {
          final dataList = getDataList(response);
          if (dataList == null || dataList.isEmpty) {
            if (endIfNullOrEmpty) isEnd = true;
            if (isRefresh) {
              loadingState.value = Success(dataList);
            } else if (hasFooter) {
              loadingState.refresh();
            }
            return;
          }
          handleListResponse(dataList);
          if (isRefresh) {
            checkIsEnd(dataList.length);
            loadingState.value = Success(dataList);
          } else if (loadingState.value case Success(:final response)) {
            if (response != null) {
              response.addAll(dataList);
              checkIsEnd(response.length);
              loadingState.refresh();
            } else {
              checkIsEnd(dataList.length);
              loadingState.value = Success(dataList);
            }
          }
        }
        page++;
      } else {
        if (isRefresh) {
          if (!handleError(res is Error ? res.errMsg : null)) {
            loadingState.value = res as Error;
          }
        } else if (res is Error) {
          loadMoreError.value = true;
        }
      }
    } finally {
      if (gen == _requestGen) {
        isLoading = false;
      }
    }
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    msgSeqno = null;
    scrollController.jumpToTop();
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    _requestGen++;
    return super.onReload();
  }

  @override
  Future<LoadingState<RspSessionMsg>> customGetData() =>
      ImGrpc.syncFetchSessionMsgs(
        talkerId: talkerId,
        beginSeqno: msgSeqno != null ? Int64.ZERO : null,
        endSeqno: msgSeqno,
      );

  Future<LoadingState> onReport(Msg item, int reasonType, String reasonDesc) {
    return MsgHttp.imMsgReport(
      accusedUid: item.senderUid.toInt(),
      reasonType: reasonType,
      reasonDesc: reasonDesc,
      comment: {'group_id': 0, 'msg_key': item.msgKey.toString()},
      extra: {"msg_keys": []},
    );
  }
}
