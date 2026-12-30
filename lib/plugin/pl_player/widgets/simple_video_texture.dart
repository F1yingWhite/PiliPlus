import 'dart:async';

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit_video/media_kit_video.dart';

// ignore: camel_case_types
typedef simpleVideo = SimpleVideo;

class SimpleVideo extends StatefulWidget {
  final VideoController controller;
  final double? aspectRatio;
  final FilterQuality filterQuality;

  const SimpleVideo({
    super.key,
    required this.controller,
    this.aspectRatio,
    this.filterQuality = FilterQuality.low,
  });

  @override
  State<SimpleVideo> createState() => SimpleVideoState();
}

class SimpleVideoState extends State<SimpleVideo> {
  late double _devicePixelRatio;
  late bool _visible =
      widget.controller.player.state.width > 0 &&
      widget.controller.player.state.height > 0;
  late int _quarterTurns = _computeQuarterTurns(
    widget.controller.player.state.videoParams.rotate,
  );

  StreamSubscription<(int, int)>? _subscription;
  StreamSubscription<dynamic>? _videoParamsSubscription;

  static int _computeQuarterTurns(int? degrees) {
    final deg = degrees ?? 0;
    return ((deg ~/ 90) % 4 + 4) % 4;
  }

  void _attachSubscriptions() {
    _subscription?.cancel();
    _videoParamsSubscription?.cancel();
    final player = widget.controller.player;
    _visible = player.state.width > 0 && player.state.height > 0;
    _quarterTurns = PlatformUtils.isOhos
        ? _computeQuarterTurns(player.state.videoParams.rotate)
        : 0;
    // Do not show the video frame until width & height are available.
    _subscription = player.stream.size.listen((value) {
      final visible = value.$1 > 0 && value.$2 > 0;
      if (_visible != visible) {
        _visible = visible;
        if (mounted && !widget.controller.player.disposed) {
          // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
          widget.controller.rect.notifyListeners();
        }
      }
    });
    if (PlatformUtils.isOhos) {
      _videoParamsSubscription = player.stream.videoParams.listen((vp) {
        final turns = _computeQuarterTurns(vp.rotate);
        if (_quarterTurns != turns) {
          _quarterTurns = turns;
          if (mounted && !widget.controller.player.disposed) {
            // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
            widget.controller.rect.notifyListeners();
          }
        }
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _attachSubscriptions();
  }

  @override
  void didUpdateWidget(covariant SimpleVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _attachSubscriptions();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _videoParamsSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final ctr = widget.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([ctr.id, ctr.rect]),
      builder: (context, _) {
        final id = ctr.id.value;
        final rect = ctr.rect.value;
        if (id != null && rect != null && _visible) {
          final rawH = rect.height / _devicePixelRatio;
          final rawW = widget.aspectRatio == null
              ? rect.width / _devicePixelRatio
              : (_quarterTurns.isOdd
                    ? rawH / widget.aspectRatio!
                    : rawH * widget.aspectRatio!);
          Widget tex = SizedBox(
            width: rawW,
            height: rawH,
            child: Texture(textureId: id, filterQuality: widget.filterQuality),
          );
          if (_quarterTurns != 0) {
            tex = RotatedBox(quarterTurns: _quarterTurns, child: tex);
          }
          return tex;
        }
        return const SizedBox();
      },
    );
  }
}
