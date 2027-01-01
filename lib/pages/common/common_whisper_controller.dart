import 'package:PiliPlus/grpc/bilibili/app/im/v1.pb.dart'
    show SessionPageType, SessionId, Session;
import 'package:PiliPlus/grpc/im.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

abstract class CommonWhisperController<R>
    extends CommonListController<R, Session> {
  SessionPageType get sessionPageType;

  final Set<int> _pendingRemoveIds = {};
  final Set<SessionId> _pendingTopIds = {};
  final Set<Int64> _pendingMuteIds = {};
  bool _isClearingUnread = false;
  bool _isDeletingList = false;

  Future<void> onRemove(int index, int talkerId) async {
    if (!_pendingRemoveIds.add(talkerId)) return;
    try {
      final res = await MsgHttp.removeMsg(talkerId);
      if (isClosed) return;
      if (res.isSuccess) {
        final list = loadingState.value.dataOrNull;
        if (list != null) {
          list.removeWhere((e) => e.id.privateId.talkerUid.toInt() == talkerId);
          loadingState.refresh();
        }
        SmartDialog.showToast('删除成功');
      } else {
        res.toast();
      }
    } finally {
      _pendingRemoveIds.remove(talkerId);
    }
  }

  Future<void> onSetTop(
    Session item,
    int index,
    bool isTop,
    SessionId sessionId,
  ) async {
    if (!_pendingTopIds.add(sessionId)) return;
    try {
      final res = isTop
          ? await ImGrpc.unpinSession(sessionId: sessionId)
          : await ImGrpc.pinSession(sessionId: sessionId);
      if (isClosed) return;

      if (res.isSuccess) {
        item.isPinned = !isTop;
        if (!isTop) {
          final list = loadingState.value.dataOrNull;
          if (list != null) {
            final currentIndex = list.indexOf(item);
            if (currentIndex > 0) {
              list.insert(0, list.removeAt(currentIndex));
            }
          }
        }
        loadingState.refresh();
        SmartDialog.showToast('${isTop ? '移除' : ''}置顶成功');
      } else {
        res.toast();
      }
    } finally {
      _pendingTopIds.remove(sessionId);
    }
  }

  Future<void> onSetMute(Session item, bool isMuted, Int64 talkerUid) async {
    if (!_pendingMuteIds.add(talkerUid)) return;
    try {
      final res = await MsgHttp.setMsgDnd(
        uid: Accounts.main.mid,
        setting: isMuted ? 0 : 1,
        dndUid: talkerUid,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        item.isMuted = !isMuted;
        loadingState.refresh();
        SmartDialog.showToast('设置成功');
      } else {
        res.toast();
      }
    } finally {
      _pendingMuteIds.remove(talkerUid);
    }
  }

  Future<void> onClearUnread() async {
    if (_isClearingUnread) return;
    _isClearingUnread = true;
    try {
      final res = await ImGrpc.clearUnread(pageType: sessionPageType);
      if (isClosed) return;
      if (res.isSuccess) {
        if (loadingState.value case Success(:final response)) {
          if (response != null && response.isNotEmpty) {
            for (final item in response) {
              if (item.hasUnread()) {
                item.clearUnread();
              }
            }
            loadingState.refresh();
          }
        }
        SmartDialog.showToast('已标记为已读');
      } else {
        res.toast();
      }
    } finally {
      _isClearingUnread = false;
    }
  }

  Future<void> onDeleteList() async {
    if (_isDeletingList) return;
    _isDeletingList = true;
    try {
      final res = await ImGrpc.deleteSessionList(pageType: sessionPageType);
      if (isClosed) return;
      if (res.isSuccess) {
        loadingState.value = const Success(null);
      } else {
        res.toast();
      }
    } finally {
      _isDeletingList = false;
    }
  }
}
