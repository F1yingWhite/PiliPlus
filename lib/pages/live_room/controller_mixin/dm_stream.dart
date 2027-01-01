part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveDMStreamMixin
    on
        GetxController,
        _LiveDMTrimMixin,
        _LiveSCMixin,
        _LiveDMMixin,
        _LiveBlockMixin {
  LiveMessageStream? _msgStream;
  LiveMessageStream? get msgStream => _msgStream;
  bool _dmRunning = false;
  bool _fetchingToken = false;
  bool _hasPrefetched = false;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  static const int _kLiveDmWindowMs = 100;
  static const int _kMaxLiveDmPerWindow = 16;
  final Stopwatch _dmRateWatch = Stopwatch()..start();
  final List<int> _dmWindowTimestamps = List<int>.filled(
    _kMaxLiveDmPerWindow,
    0,
  );
  int _dmWindowHead = 0;
  int _dmWindowCount = 0;

  bool _allowLiveDanmaku() {
    final now = _dmRateWatch.elapsedMilliseconds;
    final cutoff = now - _kLiveDmWindowMs;
    while (_dmWindowCount > 0 && _dmWindowTimestamps[_dmWindowHead] <= cutoff) {
      _dmWindowHead = (_dmWindowHead + 1) % _kMaxLiveDmPerWindow;
      _dmWindowCount--;
    }
    if (_dmWindowCount >= _kMaxLiveDmPerWindow) {
      return false;
    }
    final tail = (_dmWindowHead + _dmWindowCount) % _kMaxLiveDmPerWindow;
    _dmWindowTimestamps[tail] = now;
    _dmWindowCount++;
    return true;
  }

  late final RxString title = ''.obs;
  late final RxnString onlineCount = RxnString();
  late final RxnString watchedShow = RxnString();
  Widget get watchedWidget => Obx(() {
    if (watchedShow.value case final watchedShow?) {
      return Text(
        watchedShow,
        style: const TextStyle(
          fontSize: 12,
          color: Colors.white,
        ),
      );
    }
    return const SizedBox.shrink();
  });

  void startLiveMsgStream({bool isReconnect = false}) {
    if (!isReconnect && _reconnectTimer == null) {
      _reconnectAttempt = 0;
    }
    _dmRunning = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_connectivitySub == null) {
      try {
        _connectivitySub = Connectivity().onConnectivityChanged.listen(
          (results) {
            if (isClosed || !_dmRunning || _msgStream != null) return;
            if (results.any((r) => r != ConnectivityResult.none)) {
              _reconnectAttempt = 0;
              startLiveMsgStream();
            }
          },
          onError: (_) {},
        );
      } catch (_) {}
    }
    if (!_hasPrefetched && messages.isEmpty) {
      _hasPrefetched = true;
      prefetchDM();
      if (showSuperChat) getSuperChatMsg();
    }
    if (_msgStream != null || _fetchingToken) {
      return;
    }
    if (dmInfo case final info? when info.hostList.isNotEmpty) {
      initDm(info);
      return;
    }
    dmInfo = null;
    _fetchingToken = true;
    LiveHttp.liveRoomGetDanmakuToken(roomId: roomId).then((res) {
      _fetchingToken = false;
      if (isClosed || !_dmRunning || _msgStream != null) {
        return;
      }
      if (res case Success(:final response) when response.hostList.isNotEmpty) {
        initDm(dmInfo = response);
      } else {
        _scheduleReconnect();
      }
    }).catchError((_) {
      _fetchingToken = false;
      if (!isClosed && _dmRunning) {
        _scheduleReconnect();
      }
    });
  }

  Future<void> initDm(LiveDmInfoData info) async {
    if (isClosed || !_dmRunning) return;
    if (info.hostList.isEmpty) {
      _scheduleReconnect();
      return;
    }
    _msgStream?.close();
    _msgStream =
        LiveMessageStream(
            streamToken: info.token,
            roomId: roomId,
            uid: Accounts.heartbeat.mid,
            servers: info.hostList
                .map((host) => 'wss://${host.host}:${host.wssPort}/sub')
                .toList(),
            onDisconnect: _scheduleReconnect,
          )
          ..addEventListener(_danmakuListener)
          ..init();
  }

  void _scheduleReconnect() {
    _msgStream = null;
    dmInfo = null;
    if (isClosed || !_dmRunning || _reconnectAttempt >= 5) {
      return;
    }
    _reconnectTimer?.cancel();
    final delaySec = math.min(30, 1 << (_reconnectAttempt + 1));
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      _reconnectTimer = null;
      if (isClosed || !_dmRunning || _msgStream != null) return;
      startLiveMsgStream(isReconnect: true);
    });
  }

  void addDm(dynamic msg, [DanmakuContentItem<DanmakuExtra>? item]) {
    _trimDm();
    messages.addOnly(msg);

    if (plPlayerController.showDanmaku) {
      if (item != null && plPlayerController.enableShowLiveDanmaku.value) {
        if (danmakuController case final dmCtrl?) {
          if (item.selfSend || _allowLiveDanmaku()) {
            dmCtrl.addDanmaku(item);
          }
        }
      }
      if (autoScroll && !disableAutoScroll.value) {
        _scheduleDmRefresh();
      }
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  void _danmakuListener(dynamic obj) {
    if (isClosed || !_dmRunning) return;
    if (obj is! Map || obj['cmd'] == null) return;
    _reconnectAttempt = 0;
    try {
      // logger.i(' 原始弹幕消息 ======> ${jsonEncode(obj)}');
      switch (obj['cmd']) {
        case 'DANMU_MSG':
          final info = obj['info'];
          final first = info[0];
          final content = first[15];
          final user = content['user'];
          // final midHash = first[7];
          final uid = user['uid'] as int;
          final msg = info[1];
          if (isBlocked(msg, uid)) {
            return;
          }
          final Map<String, dynamic> extra = jsonDecode(content['extra']);
          final name = user['base']['name'];
          BaseEmote? uemote;
          if (first[13] case Map<String, dynamic> map) {
            uemote = BaseEmote.fromJson(map);
          }
          final checkInfo = info[9];
          final liveExtra = LiveDanmaku(
            id: extra['id_str'],
            mid: uid,
            dmType: extra['dm_type'],
            ts: checkInfo['ts'],
            ct: checkInfo['ct'],
          );
          Owner? reply;
          final replyMid = extra['reply_mid'];
          if (replyMid != null && replyMid != 0) {
            reply = Owner(
              mid: replyMid,
              name: extra['reply_uname'],
            );
          }
          addDm(
            DanmakuMsg(
              name: name,
              text: msg,
              emots: (extra['emots'] as Map<String, dynamic>?)?.map(
                (k, v) => MapEntry(k, BaseEmote.fromJson(v)),
              ),
              uemote: uemote,
              extra: liveExtra,
              reply: reply,
              medalInfo: GlobalData().showMedal
                  ? UinfoMedal.lightMedal(user['medal'])
                  : null,
            ),
            DanmakuContentItem(
              msg,
              color: DanmakuOptions.blockColorful
                  ? Colors.white
                  : DmUtils.decimalToColor(extra['color']),
              type: DmUtils.getPosition(extra['mode']),
              // extra['send_from_me'] is invalid
              selfSend: isMainLogin && uid == mid,
              extra: liveExtra,
            ),
          );
          break;
        case 'SUPER_CHAT_MESSAGE' when showSuperChat:
          final item = SuperChatItem.fromJson(obj['data'], roomId);
          if (superChatMsg.length >= 200) {
            superChatMsg.removeRange(150, superChatMsg.length);
          }
          superChatMsg.insert(0, item);
          addDm(item);
          if (!enableFSSC) return;
          if ((Platform.isAndroid && AndroidHelper.isPipMode) ||
              (PlatformUtils.isOhos && OhosPipHelper.isActive)) {
            return;
          }
          if (plPlayerController.showDanmaku &&
              (isFullScreen || plPlayerController.isDesktopPip)) {
            fsSC.value = item.copyWith(
              endTime: math.min(
                item.endTime,
                DateTime.now().millisecondsSinceEpoch ~/ 1000 + 10,
              ),
            );
          }
          break;
        // case 'SUPER_CHAT_MESSAGE_DELETE' when showSuperChat:
        //   if (obj['roomid'] == roomId) {
        //     final ids = obj['data']?['ids'] as List?;
        //     if (ids != null && ids.isNotEmpty) {
        //       if (superChatType == .valid) {
        //         superChatMsg.removeWhere((e) => ids.contains(e.id));
        //       } else {
        //         bool? refresh;
        //         for (final id in ids) {
        //           if (superChatMsg.firstWhereOrNull((e) => e.id == id)
        //               case final item?) {
        //             item.deleted = true;
        //             refresh ??= true;
        //           }
        //         }
        //         if (refresh ?? false) {
        //           superChatMsg.refresh();
        //         }
        //       }
        //     }
        //   }
        case 'WATCHED_CHANGE':
          watchedShow.value = obj['data']['text_large'];
          break;
        case 'ONLINE_RANK_COUNT':
          onlineCount.value = NumUtils.numFormat(obj['data']['count']);
          break;
        case 'ROOM_CHANGE':
          title.value = obj['data']['title'];
          break;
        case 'MESSAGEBOX_USER_MEDAL_CHANGE':
          if (kDebugMode) {
            debugPrint(Utils.jsonEncoder.convert(obj));
          }
          if (isMainLogin) {
            final json = obj['data']['uinfo_medal'];
            final updateRuid = json['ruid'];
            final medalRuid = medal.rawValue?.ruid;
            if (medalRuid == updateRuid ||
                (medalRuid == null && updateRuid == ruid)) {
              medal.value = .fromJson(json);
            }
          }
          break;
      }
    } catch (e, s) {
      if (kDebugMode) {
        Utils.reportError(e, s);
      }
    }
  }

  void stopLiveMsgStream() {
    _dmRunning = false;
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _cancelDmRefreshTimer();
    _dmWindowHead = 0;
    _dmWindowCount = 0;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempt = 0;
    _msgStream?.close();
    _msgStream = null;
  }
}
