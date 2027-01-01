part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveDMTrimMixin on _LiveDataMixin, _LiveDMMixin {
  static const int _kCompactThreshold = 4096;

  int chatSimpleIndex = 0;
  int _trimDmIndex = 0;
  int get trimDmIndex => _trimDmIndex;
  int compactGen = 0;

  void _trimDm() {
    final trimCount = messages.length - _trimDmIndex;
    if (trimCount > _kTrimCount) {
      final endIndex = messages.length - _kMaxChatCount;
      final canTrim =
          (chatSimpleIndex - endIndex) > _kSafeTrimIndex ||
          !plPlayerController.showDanmaku ||
          trimCount > _kMaxChatCount * 3;
      if (canTrim && endIndex > _trimDmIndex) {
        messages.fillRangeOnly(_trimDmIndex, endIndex);
        _trimDmIndex = endIndex;
      }
    }
    if (_trimDmIndex >= _kCompactThreshold &&
        _trimDmIndex <= messages.length &&
        autoScroll &&
        !disableAutoScroll.value) {
      final removed = _trimDmIndex;
      _trimDmIndex = 0;
      chatSimpleIndex = math.max(0, chatSimpleIndex - removed);
      compactGen++;
      _cancelDmRefreshTimer();
      EasyThrottle.cancel(_dmThrottleTag);
      if (!plPlayerController.showDanmaku || !scrollController.hasClients) {
        messages.rawValue.removeRange(0, removed);
        builtLength = -1;
        _needsScrollReset = true;
      } else {
        _needsScrollReset = false;
        _resetScrollPositions();
        messages.removeRange(0, removed);
        WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);
      }
    }
  }
}
