part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveDMMixin
    on GetxController, _LiveDataMixin, _LiveSCMixin, _LiveBlockMixin {
  LiveDmInfoData? dmInfo;
  List<RichTextItem>? savedDanmaku;

  int builtLength = 0;
  final messages = <dynamic>[].obs;
  bool get shouldRefresh => builtLength != messages.length;

  bool autoScroll = true;
  late final disableAutoScroll = false.obs;
  late final ScrollController scrollController;
  late final String _dmThrottleTag = 'liveDm_$hashCode';
  bool _needsScrollReset = false;

  static const Duration _dmRefreshInterval = Duration(milliseconds: 120);
  Timer? _dmRefreshTimer;

  void _scheduleDmRefresh() {
    _dmRefreshTimer ??= Timer(_dmRefreshInterval, _flushDmRefresh);
  }

  void _resetScrollPositions() {
    if (scrollController.hasClients) {
      for (final pos in scrollController.positions) {
        // ignore: invalid_use_of_protected_member
        pos.forcePixels(0);
      }
    }
  }

  void _flushDmRefresh() {
    _dmRefreshTimer = null;
    if (isClosed) return;
    if (plPlayerController.showDanmaku &&
        autoScroll &&
        !disableAutoScroll.value &&
        (_needsScrollReset || shouldRefresh)) {
      if (_needsScrollReset) {
        _needsScrollReset = false;
        EasyThrottle.cancel(_dmThrottleTag);
        _resetScrollPositions();
        messages.refresh();
        WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);
        return;
      }
      messages.refresh();
      scrollToBottom();
    }
  }

  void _cancelDmRefreshTimer() {
    _dmRefreshTimer?.cancel();
    _dmRefreshTimer = null;
  }

  @override
  void onInit() {
    scrollController = ScrollController()..addListener(_scrollListener);
    super.onInit();
  }

  Future<void> prefetchDM() async {
    final res = await LiveHttp.liveRoomDmPrefetch(roomId: roomId);
    if (isClosed) return;
    if (res case Success(:final response)) {
      if (response != null && response.isNotEmpty) {
        messages.addAll(
          response.where((item) => !isBlocked(item.text, item.extra.mid)),
        );
        scrollToBottom();
      }
    } else {
      if (kDebugMode) {
        Utils.reportError(res.toString());
      }
    }
  }

  void refreshMsgIfNeeded() {
    if (_needsScrollReset) {
      _needsScrollReset = false;
      _cancelDmRefreshTimer();
      EasyThrottle.cancel(_dmThrottleTag);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isClosed) return;
        _resetScrollPositions();
        messages.refresh();
        WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);
      });
    } else if (shouldRefresh) {
      _cancelDmRefreshTimer();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isClosed) return;
        messages.refresh();
      });
    }
  }

  void scrollToBottom() {
    EasyThrottle.throttle(
      _dmThrottleTag,
      const Duration(milliseconds: 500),
      () => WidgetsBinding.instance.addPostFrameCallback(_scrollToBottom),
    );
  }

  void _scrollToBottom([_]) {
    if (isClosed) return;
    final pos = scrollController.positions.lastOrNull;
    if (pos != null && pos.hasContentDimensions) {
      pos.animateTo(
        pos.maxScrollExtent,
        duration: const Duration(milliseconds: 500),
        curve: Curves.linearToEaseOut,
      );
    }
  }

  void handleJumpToBottom() {
    disableAutoScroll.value = false;
    _cancelDmRefreshTimer();
    if (_needsScrollReset) {
      _needsScrollReset = false;
      EasyThrottle.cancel(_dmThrottleTag);
      _resetScrollPositions();
      messages.refresh();
      WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);
    } else if (shouldRefresh) {
      messages.refresh();
      WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);
    } else {
      _jumpToBottom();
    }
  }

  void _jumpToBottom([_]) {
    if (isClosed) return;
    final pos = scrollController.positions.lastOrNull;
    if (pos != null && pos.hasContentDimensions) {
      pos.jumpTo(pos.maxScrollExtent);
    }
  }

  void _scrollListener() {
    final pos = scrollController.positions.lastOrNull;
    if (pos == null) return;
    final userScrollDirection = pos.userScrollDirection;
    if (userScrollDirection == .forward) {
      disableAutoScroll.value = true;
    } else if (userScrollDirection == .reverse) {
      if (pos.maxScrollExtent - pos.pixels <= 100 && disableAutoScroll.value) {
        disableAutoScroll.value = false;
        refreshMsgIfNeeded();
      }
    }
  }

  @override
  void onClose() {
    _cancelDmRefreshTimer();
    EasyThrottle.cancel(_dmThrottleTag);
    messages.clear();
    savedDanmaku?.clear();
    savedDanmaku = null;
    scrollController
      ..removeListener(_scrollListener)
      ..dispose();
    super.onClose();
  }
}
