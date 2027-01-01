import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class BottomControl extends StatelessWidget {
  const BottomControl({
    super.key,
    required this.isFullScreen,
    required this.toolbarAnimCtr,
    required this.controller,
    required this.buildBottomControl,
    required this.videoDetailController,
  });

  final bool isFullScreen;
  final AnimationController toolbarAnimCtr;
  final PlPlayerController controller;
  final ValueGetter<Widget> buildBottomControl;
  final VideoDetailController videoDetailController;

  void onDragStart(ThumbDragDetails duration) {
    feedBack();
    controller.onSeekStart(duration.seconds);
  }

  void onDragUpdate(ThumbDragDetails duration) {
    if (!controller.isFileSource && controller.showSeekPreview) {
      controller.updatePreviewIndex(duration.seconds);
      if (controller.hoverDx != null) {
        controller.hoverDx = duration.localPosition.dx;
      }
    }
    controller.seekPosition.value = duration.seconds;
  }

  void onDragCancel() {
    controller
      ..hoverDx = null
      ..onSeekEnd();
  }

  void onSeek(int milliseconds) {
    controller
      ..hoverDx = null
      ..position.value = milliseconds ~/ 1000
      ..onSeekEnd()
      ..seekTo(Duration(milliseconds: milliseconds));
  }

  void _onHover(double dx, int seconds) {
    if (toolbarAnimCtr.isAnimating) return;
    if (controller.isSeeking.rawValue) return;
    controller
      ..hoverDx = dx
      ..seekPosition.value = seconds
      ..updatePreviewIndex(seconds);
  }

  void _onExit() {
    if (controller.isSeeking.rawValue || controller.hoverDx == null) {
      return;
    }
    controller
      ..hidePreview()
      ..hideTaskControls();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final primary = colorScheme.isLight
        ? colorScheme.inversePrimary
        : colorScheme.primary;
    final thumbGlowColor = primary.withAlpha(80);
    final bufferedBarColor = primary.withValues(alpha: 0.4);

    final enableHover =
        PlatformUtils.isDesktop &&
        controller.showSeekPreview &&
        !controller.isFileSource;

    return Padding(
      padding: const .symmetric(horizontal: 10, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 7),
            child: _ToolbarStatusVisibility(
              animation: toolbarAnimCtr,
              child: RepaintBoundary(
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomCenter,
                  children: [
                    RepaintBoundary(
                      child: Obx(
                        () => ProgressBar(
                          progress: controller.progress,
                          buffered: controller.buffered.value,
                          total: controller.duration.value,
                          progressBarColor: primary,
                          baseBarColor: const Color(0x33FFFFFF),
                          bufferedBarColor: bufferedBarColor,
                          thumbColor: primary,
                          thumbGlowColor: thumbGlowColor,
                          barHeight: 3.5,
                          thumbRadius: 7,
                          thumbGlowRadius: 25,
                          onDragStart: onDragStart,
                          onDragUpdate: onDragUpdate,
                          onDragCancel: onDragCancel,
                          onSeek: onSeek,
                          onHover: enableHover ? _onHover : null,
                          onExit: enableHover ? _onExit : null,
                        ),
                      ),
                    ),
                    if (controller.enableBlock)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 5.25,
                        child: Obx(
                          () =>
                              videoDetailController
                                  .segmentProgressList
                                  .isNotEmpty
                              ? SegmentProgressBar(
                                  segments:
                                      videoDetailController.segmentProgressList,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    if (controller.showViewPoints)
                      Obx(
                        () =>
                            videoDetailController.viewPointList.isNotEmpty &&
                                videoDetailController.showVP.value
                            ? Padding(
                                padding: const .only(bottom: 8.75),
                                child: ViewPointSegmentProgressBar(
                                  segments: videoDetailController.viewPointList,
                                  onSeek: PlatformUtils.isDesktop
                                      ? controller.seekTo
                                      : null,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    Obx(
                      () {
                        if (videoDetailController.showDmTrendChart.value) {
                          if (videoDetailController.dmTrend.value?.dataOrNull
                              case final list?) {
                            return buildDmChart(
                              primary,
                              list,
                              videoDetailController,
                              4.5,
                            );
                          }
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          buildBottomControl(),
        ],
      ),
    );
  }
}

class _ToolbarStatusVisibility extends ToolbarStatusVisibility {
  const _ToolbarStatusVisibility({
    required super.animation,
    required super.child,
  });
}

class ToolbarStatusVisibility extends StatefulWidget {
  const ToolbarStatusVisibility({
    super.key,
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  State<ToolbarStatusVisibility> createState() =>
      _ToolbarStatusVisibilityState();
}

class _ToolbarStatusVisibilityState extends State<ToolbarStatusVisibility> {
  late bool _visible;

  @override
  void initState() {
    super.initState();
    _visible = widget.animation.status != AnimationStatus.dismissed;
    widget.animation.addStatusListener(_onStatusChanged);
  }

  @override
  void didUpdateWidget(ToolbarStatusVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_onStatusChanged);
      widget.animation.addStatusListener(_onStatusChanged);
      _visible = widget.animation.status != AnimationStatus.dismissed;
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatusChanged);
    super.dispose();
  }

  void _onStatusChanged(AnimationStatus status) {
    final visible = status != AnimationStatus.dismissed;
    if (_visible != visible && mounted) {
      setState(() => _visible = visible);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _visible ? widget.child : const SizedBox.shrink();
  }
}
