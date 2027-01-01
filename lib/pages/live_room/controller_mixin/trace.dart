part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveTraceMixin on GetxController, _LiveDataMixin {
  Timer? _liveTraceTimer;
  LiveTraceReq? _liveTraceReq;
  LiveTraceResp? _liveTraceResp;
  int _traceGen = 0;
  bool _traceInFlight = false;
  int get _liveTraceInterval {
    final interval = _liveTraceResp?.interval;
    return (interval != null && interval > 0)
        ? interval
        : LiveTraceResp.kInterval;
  }

  Future<void> _initLiveTraceIfNeeded() async {
    if (isClosed || !isLoaded.value || !heartbeat.isLogin) return;
    try {
      // id
      final ruid = this.ruid!;
      final roomInfo = roomInfoH5.rawValue?.roomInfo;
      if (roomInfo == null) {
        Utils.reportError('liveTrace: null roomInfo');
        return;
      }
      final parentAreaId = roomInfo.parentAreaId!;
      final areaId = roomInfo.areaId!;

      // liveBuvid
      final cookies = await heartbeat.cookieJar.loadForRequest(
        Uri.parse(HttpString.baseUrl),
      );
      final liveBuvid = cookies
          .firstWhereOrNull((cookie) => cookie.name == 'LIVE_BUVID')
          ?.value;
      if (isClosed) return;
      if (liveBuvid == null) {
        Utils.reportError('liveTrace: null liveBuvid');
        return;
      }

      _liveTraceReq = LiveTraceReq(
        parentAreaId: parentAreaId,
        areaId: areaId,
        roomId: roomId,
        liveBuvid: liveBuvid,
        ruid: ruid,
      );
      _startLiveTraceTimer();
    } catch (_) {
      if (kDebugMode) rethrow;
    }
  }

  void _startLiveTraceTimer() {
    if (_liveTraceReq == null || isClosed || _liveTraceTimer != null) {
      return;
    }
    _traceGen++;
    _traceInFlight = false;
    _liveTraceReq!.seqId = 0; // reset
    _onLiveTrace();
    _liveTraceTimer = Timer.periodic(
      Duration(seconds: _liveTraceInterval),
      _onLiveTrace,
    );
  }

  void _stopLiveTraceTimer() {
    _traceGen++;
    _traceInFlight = false;
    _liveTraceTimer?.cancel();
    _liveTraceTimer = null;
  }

  Future<void> _onLiveTrace([_]) async {
    if (isClosed || _liveTraceReq == null || _traceInFlight) return;
    final gen = _traceGen;
    _traceInFlight = true;
    try {
      if (kDebugMode) logger.i('liveTraceReq: $_liveTraceReq');
      final resp = _liveTraceResp;
      final isEnter = _liveTraceReq!.seqId == 0 || resp == null;
      final res = isEnter
          ? await LiveHttp.liveTraceE(
              traceReq: _liveTraceReq!,
              heartbeat: heartbeat,
            )
          : await LiveHttp.liveTraceX(
              traceReq: _liveTraceReq!,
              traceResp: resp,
              heartbeat: heartbeat,
            );
      if (isClosed || gen != _traceGen) return;
      if (res case Success(:final response)) {
        _liveTraceReq!.seqId++;
        if (kDebugMode) logger.i('liveTraceResp: $response');
        // update interval
        final newInterval = response.interval;
        if (_liveTraceTimer != null &&
            newInterval > 0 &&
            _liveTraceInterval != newInterval) {
          _liveTraceTimer?.cancel();
          _liveTraceTimer = Timer.periodic(
            Duration(seconds: newInterval),
            _onLiveTrace,
          );
        }

        _liveTraceResp = response;
      } else {
        Utils.reportError('live trace error: $res');
        _stopLiveTraceTimer();
      }
    } finally {
      if (gen == _traceGen) {
        _traceInFlight = false;
      }
    }
  }
}
