import 'package:flutter/widgets.dart';

import 'package:media_kit_video/src/subtitle/subtitle_view.dart';
import 'package:media_kit_video/src/video_controller/video_controller.dart';

/// Builder signature for custom video overlay controls.
typedef VideoControlsBuilder = Widget Function(VideoState state);

/// Renders a [VideoController] Flutter `Texture` with [BoxFit], aspect ratio,
/// rotation, optional [SubtitleView], and optional overlay [controls].
class Video extends StatefulWidget {
  final VideoController controller;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Color fill;
  final Alignment alignment;
  final double? aspectRatio;
  final FilterQuality filterQuality;
  final VideoControlsBuilder? controls;
  final SubtitleViewConfiguration subtitleViewConfiguration;
  final bool wakelock;
  final bool pauseUponEnteringBackgroundMode;
  final bool resumeUponEnteringForegroundMode;
  final Future<void> Function()? onEnterFullscreen;
  final Future<void> Function()? onExitFullscreen;

  const Video({
    super.key,
    required this.controller,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.fill = const Color(0xFF000000),
    this.alignment = Alignment.center,
    this.aspectRatio,
    this.filterQuality = FilterQuality.low,
    this.controls,
    this.subtitleViewConfiguration = const SubtitleViewConfiguration(),
    this.wakelock = true,
    this.pauseUponEnteringBackgroundMode = true,
    this.resumeUponEnteringForegroundMode = false,
    this.onEnterFullscreen,
    this.onExitFullscreen,
  });

  @override
  State<Video> createState() => VideoState();
}

class VideoState extends State<Video> {
  @override
  Widget build(BuildContext context) {
    final ctr = widget.controller;
    final listenable = Listenable.merge(<Listenable>[
      ctr.id,
      ctr.rect,
      ctr.player.videoRotationNotifier,
    ]);

    Widget surface = ColoredBox(
      color: widget.fill,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ListenableBuilder(
            listenable: listenable,
            builder: (context, _) {
              final textureId = ctr.id.value;
              final rect = ctr.rect.value;
              if (textureId == null ||
                  rect == null ||
                  rect.width <= 0 ||
                  rect.height <= 0) {
                return const SizedBox.shrink();
              }

              final dpr = MediaQuery.devicePixelRatioOf(context);
              final quarterTurns =
                  ((ctr.player.videoRotationNotifier.value ~/ 90) % 4 + 4) % 4;
              final rawH = rect.height / dpr;
              final rawW = widget.aspectRatio == null
                  ? rect.width / dpr
                  : (quarterTurns.isOdd
                        ? rawH / widget.aspectRatio!
                        : rawH * widget.aspectRatio!);

              return FittedBox(
                fit: widget.fit,
                alignment: widget.alignment,
                clipBehavior: Clip.hardEdge,
                child: RotatedBox(
                  quarterTurns: quarterTurns,
                  child: SizedBox(
                    width: rawW,
                    height: rawH,
                    child: Texture(
                      textureId: textureId,
                      filterQuality: widget.filterQuality,
                    ),
                  ),
                ),
              );
            },
          ),
          if (widget.subtitleViewConfiguration.visible)
            Positioned.fill(
              child: IgnorePointer(
                child: SubtitleView(
                  controller: ctr,
                  configuration: widget.subtitleViewConfiguration,
                ),
              ),
            ),
          if (widget.controls != null)
            Positioned.fill(child: widget.controls!(this)),
        ],
      ),
    );

    if (widget.aspectRatio != null &&
        widget.width == null &&
        widget.height == null) {
      surface = AspectRatio(aspectRatio: widget.aspectRatio!, child: surface);
    }

    if (widget.width != null || widget.height != null) {
      surface = SizedBox(
        width: widget.width,
        height: widget.height,
        child: surface,
      );
    }

    return surface;
  }
}
