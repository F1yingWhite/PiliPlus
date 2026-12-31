import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

class PlayOrPauseButton extends StatefulWidget {
  final PlPlayerController plPlayerController;

  const PlayOrPauseButton({
    super.key,
    required this.plPlayerController,
  });

  @override
  PlayOrPauseButtonState createState() => PlayOrPauseButtonState();
}

class PlayOrPauseButtonState extends State<PlayOrPauseButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller;
  late final CurvedAnimation _progress;
  StreamSubscription<DataStatus>? _dataStatusSubscription;
  StreamSubscription<bool>? subscription;
  Player? player;
  bool _isPlaying = false;

  void _subscribeDataStatus() {
    _dataStatusSubscription?.cancel();
    _dataStatusSubscription = widget.plPlayerController.dataStatus.listen((_) {
      if (!mounted) return;
      final currentPlayer = widget.plPlayerController.videoPlayerController;
      if (!identical(currentPlayer, player)) {
        _bindPlayer();
      }
    });
  }

  void _bindPlayer({bool notify = true}) {
    subscription?.cancel();
    subscription = null;
    final currentPlayer = widget.plPlayerController.videoPlayerController;
    if (currentPlayer == null || currentPlayer.disposed) {
      player = null;
      controller.value = 0;
      if (_isPlaying) {
        _isPlaying = false;
        if (notify && mounted) {
          setState(() {});
        }
      }
      return;
    }
    player = currentPlayer;
    final playing = currentPlayer.state.playing;
    controller.value = playing ? 1 : 0;
    if (_isPlaying != playing) {
      _isPlaying = playing;
      if (notify && mounted) {
        setState(() {});
      }
    }
    subscription = currentPlayer.stream.playing.listen((playing) {
      if (!mounted) return;
      if (playing) {
        controller.forward();
      } else {
        controller.reverse();
      }
      if (_isPlaying != playing) {
        setState(() {
          _isPlaying = playing;
        });
      }
    });
  }

  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _progress = CurvedAnimation(
      parent: controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _subscribeDataStatus();
    _bindPlayer(notify: false);
  }

  @override
  void didUpdateWidget(PlayOrPauseButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.plPlayerController, widget.plPlayerController)) {
      _subscribeDataStatus();
      _bindPlayer(notify: false);
    } else if (!identical(
      widget.plPlayerController.videoPlayerController,
      player,
    )) {
      _bindPlayer(notify: false);
    }
  }

  @override
  void dispose() {
    _dataStatusSubscription?.cancel();
    _dataStatusSubscription = null;
    subscription?.cancel();
    subscription = null;
    player = null;
    _progress.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 42,
      height: 34,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.plPlayerController.onDoubleTapCenter,
        child: Center(
          child: RepaintBoundary(
            child: AnimatedIcon(
              semanticLabel: _isPlaying ? '暂停' : '播放',
              progress: _progress,
              icon: AnimatedIcons.play_pause,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}
