import 'dart:convert';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/pages/danmaku/controller.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:material_ui/material_ui.dart';

/// 传入播放器控制器，监听播放进度，加载对应弹幕
class PlDanmaku extends StatefulWidget {
  final int cid;
  final PlPlayerController playerController;
  final bool isPipMode;
  final bool isFullScreen;
  final bool isFileSource;
  final String? entryDirPath;

  const PlDanmaku({
    super.key,
    required this.cid,
    required this.playerController,
    this.isPipMode = false,
    required this.isFullScreen,
    required this.isFileSource,
    this.entryDirPath,
  });

  @override
  State<PlDanmaku> createState() => _PlDanmakuState();

  bool get notFullscreen => !isFullScreen || isPipMode;
}

class _PlDanmakuState extends State<PlDanmaku> {
  PlPlayerController get playerController => widget.playerController;

  late PlDanmakuController _plDanmakuController;
  DanmakuController<DanmakuExtra>? _controller;
  int latestAddedPosition = -1;

  @override
  void initState() {
    super.initState();
    _plDanmakuController = PlDanmakuController(
      widget.cid,
      playerController,
      widget.isFileSource,
      entryDirPath: widget.entryDirPath,
    );
    if (playerController.enableShowDanmaku.value) {
      if (widget.isFileSource) {
        _plDanmakuController.initFileDmIfNeeded();
      } else {
        _plDanmakuController.queryDanmaku(
          DmUtils.calcSegment(playerController.positionInMilliseconds),
        );
      }
    }
    playerController
      ..addStatusLister(playerListener)
      ..addPositionListener(videoPositionListen);
  }

  @override
  void didUpdateWidget(PlDanmaku oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controllerChanged =
        widget.playerController != oldWidget.playerController;
    final sourceTypeChanged = widget.isFileSource != oldWidget.isFileSource;
    if (controllerChanged) {
      oldWidget.playerController
        ..removePositionListener(videoPositionListen)
        ..removeStatusLister(playerListener);
      if (oldWidget.playerController.danmakuController == _controller) {
        oldWidget.playerController.danmakuController = null;
      }
      widget.playerController
        ..addStatusLister(playerListener)
        ..addPositionListener(videoPositionListen);
      if (_controller case final controller?) {
        widget.playerController.danmakuController = controller;
        if (widget.playerController.playerStatus.isPlaying) {
          controller.resume();
        } else {
          controller.pause();
        }
      }
    }
    if (controllerChanged || sourceTypeChanged) {
      latestAddedPosition = -1;
      _controller?.clear();
      _plDanmakuController.dispose();
      _plDanmakuController = PlDanmakuController(
        widget.cid,
        playerController,
        widget.isFileSource,
        entryDirPath: widget.entryDirPath,
      );
      if (playerController.enableShowDanmaku.value) {
        if (widget.isFileSource) {
          _plDanmakuController.initFileDmIfNeeded();
        } else {
          _plDanmakuController.queryDanmaku(
            DmUtils.calcSegment(playerController.positionInMilliseconds),
          );
        }
      }
    } else if (widget.cid != oldWidget.cid ||
        widget.entryDirPath != oldWidget.entryDirPath) {
      latestAddedPosition = -1;
      _controller?.clear();
      _plDanmakuController.reset(
        widget.cid,
        entryDirPath: widget.entryDirPath,
      );
      if (playerController.enableShowDanmaku.value) {
        if (widget.isFileSource) {
          _plDanmakuController.initFileDmIfNeeded();
        } else {
          _plDanmakuController.queryDanmaku(
            DmUtils.calcSegment(playerController.positionInMilliseconds),
          );
        }
      }
    }
    if (oldWidget.notFullscreen != widget.notFullscreen &&
        !DanmakuOptions.sameFontScale) {
      _controller?.updateOption(
        DanmakuOptions.get(
          notFullscreen: widget.notFullscreen,
          speed: playerController.playbackSpeed,
        ),
      );
    }
  }

  // 播放器状态监听
  void playerListener(PlayerStatus status) {
    if (_controller case final controller?) {
      if (status.isPlaying) {
        controller.resume();
      } else {
        controller.pause();
      }
    }
  }

  static const int _maxAddedPerTick = 20;
  static const int _maxAttemptedPerTick = 48;

  @pragma('vm:notify-debugger-on-exception')
  void videoPositionListen(Duration position) {
    if (_controller == null || !playerController.enableShowDanmaku.value) {
      return;
    }

    if (!playerController.showDanmaku && !widget.isPipMode) {
      return;
    }

    if (!playerController.playerStatus.isPlaying) {
      return;
    }

    int currentPosition = position.inMilliseconds;
    currentPosition -= currentPosition % 100; //取整百的毫秒数
    if (currentPosition == latestAddedPosition) {
      return;
    }
    if (!_plDanmakuController.isSegmentLoaded(currentPosition)) {
      _plDanmakuController.getCurrentDanmaku(currentPosition);
      return;
    }
    final int startPosition;
    if (latestAddedPosition < 0 ||
        currentPosition < latestAddedPosition ||
        currentPosition - latestAddedPosition > 1000) {
      startPosition = currentPosition;
    } else {
      startPosition = latestAddedPosition + 100;
    }
    latestAddedPosition = currentPosition;

    final blockTypes = DanmakuOptions.blockTypes;
    final hideScroll = blockTypes.contains(2);
    final hideBottom = blockTypes.contains(4);
    final hideTop = blockTypes.contains(5);
    final hideSpecial = blockTypes.contains(7);
    final blockColorful = DanmakuOptions.blockColorful;
    final danmakuWeight = DanmakuOptions.danmakuWeight;
    int addedInTick = 0;
    int attemptedInTick = 0;
    for (int pos = startPosition; pos <= currentPosition; pos += 100) {
      final List<DanmakuElem>? currentDanmakuList = _plDanmakuController
          .getCurrentDanmaku(pos);
      if (currentDanmakuList == null) continue;
      for (DanmakuElem e in currentDanmakuList) {
        if (!e.isSelf) {
          if (e.weight < danmakuWeight) continue;
          final isBlockedType = switch (e.mode) {
            4 => hideBottom,
            5 => hideTop,
            7 => hideSpecial,
            _ => hideScroll,
          };
          if (isBlockedType) continue;
          if (addedInTick >= _maxAddedPerTick ||
              attemptedInTick >= _maxAttemptedPerTick) {
            continue;
          }
        }
        attemptedInTick++;
        if (e.mode == 7) {
          try {
            if (_controller!.addDanmaku(
              SpecialDanmakuContentItem.fromList(
                DmUtils.decimalToColor(e.color),
                e.fontsize.toDouble(),
                jsonDecode(e.content.replaceAll('\n', '\\n')),
                extra: VideoDanmaku(
                  id: e.id.toInt(),
                  mid: e.midHash,
                  like: e.likeCount.toInt(),
                ),
              ),
            )) {
              addedInTick++;
            }
          } catch (_) {}
        } else {
          if (_controller!.addDanmaku(
            DanmakuContentItem(
              e.content,
              color: blockColorful
                  ? Colors.white
                  : DmUtils.decimalToColor(e.color),
              type: DmUtils.getPosition(e.mode),
              isColorful:
                  playerController.showVipDanmaku &&
                  e.colorful == DmColorfulType.VipGradualColor,
              count: e.count > 1 ? e.count : null,
              selfSend: e.isSelf,
              extra: VideoDanmaku(
                id: e.id.toInt(),
                mid: e.midHash,
                like: e.likeCount.toInt(),
              ),
            ),
          )) {
            addedInTick++;
          }
        }
      }
    }
  }

  @override
  void dispose() {
    playerController
      ..removePositionListener(videoPositionListen)
      ..removeStatusLister(playerListener);
    if (playerController.danmakuController == _controller) {
      playerController.danmakuController = null;
    }
    _plDanmakuController.dispose();
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final option = DanmakuOptions.get(
      notFullscreen: widget.notFullscreen,
      speed: playerController.playbackSpeed,
    );
    final screen = DanmakuScreen<DanmakuExtra>(
      createdController: (e) {
        playerController.danmakuController = _controller = e;
        if (!playerController.playerStatus.isPlaying) {
          e.pause();
        }
      },
      option: option,
    );
    if (PlatformUtils.isOhos) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      if (dpr > 2.0) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(devicePixelRatio: 2.0),
          child: screen,
        );
      }
    }
    return screen;
  }
}
