import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:media_kit_video/src/video_controller/video_controller.dart';

/// Styling and layout configuration for [SubtitleView].
///
/// Includes PiliPlus's custom [strokeStyle] for outlined subtitle rendering.
class SubtitleViewConfiguration {
  final bool visible;
  final TextStyle style;
  final TextStyle? strokeStyle;
  final TextAlign textAlign;
  final EdgeInsets padding;
  final double? textScaleFactor;
  final TextScaler? textScaler;

  const SubtitleViewConfiguration({
    this.visible = true,
    this.style = const TextStyle(
      height: 1.4,
      fontSize: 24.0,
      letterSpacing: 0.0,
      wordSpacing: 0.0,
      color: Color(0xFFFFFFFF),
      fontWeight: FontWeight.normal,
      backgroundColor: Color(0xAA000000),
    ),
    this.strokeStyle,
    this.textAlign = TextAlign.center,
    this.padding = const EdgeInsets.fromLTRB(16.0, 0.0, 16.0, 24.0),
    this.textScaleFactor,
    this.textScaler,
  });
}

/// Renders synchronized subtitles emitted by `controller.player.stream.subtitle`
/// with optional outline stroke and vertical drag-to-reposition support.
class SubtitleView extends StatefulWidget {
  final VideoController controller;
  final SubtitleViewConfiguration configuration;
  final bool enableDragSubtitle;
  final ValueChanged<EdgeInsets>? onUpdatePadding;

  const SubtitleView({
    super.key,
    required this.controller,
    this.configuration = const SubtitleViewConfiguration(),
    this.enableDragSubtitle = false,
    this.onUpdatePadding,
  });

  @override
  State<SubtitleView> createState() => _SubtitleViewState();
}

class _SubtitleViewState extends State<SubtitleView> {
  late List<String> _subtitle;
  StreamSubscription<List<String>>? _subscription;
  double _dragBottomDelta = 0.0;

  @override
  void initState() {
    super.initState();
    _subtitle = widget.controller.player.state.subtitle;
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant SubtitleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.controller.player != widget.controller.player) {
      _subscription?.cancel();
      _subtitle = widget.controller.player.state.subtitle;
      _subscribe();
    }
    if (oldWidget.configuration.padding != widget.configuration.padding) {
      _dragBottomDelta = 0.0;
    }
  }

  void _subscribe() {
    _subscription = widget.controller.player.stream.subtitle.listen((lines) {
      if (!mounted) return;
      if (!widget.configuration.visible) {
        _subtitle = lines;
        return;
      }
      setState(() {
        _subtitle = lines;
      });
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.configuration;
    if (!config.visible) {
      return const SizedBox.shrink();
    }

    final text = _subtitle
        .where((line) => line.trim().isNotEmpty)
        .join('\n')
        .trim();
    if (text.isEmpty) {
      return const SizedBox.shrink();
    }

    final effectiveScaler =
        config.textScaler ??
        (config.textScaleFactor != null
            ? TextScaler.linear(config.textScaleFactor!)
            : MediaQuery.textScalerOf(context));

    final bottomPadding = (config.padding.bottom + _dragBottomDelta).clamp(
      0.0,
      200.0,
    );
    final effectivePadding = config.padding.copyWith(bottom: bottomPadding);

    Widget textWidget = Text(
      text,
      style: config.style,
      textAlign: config.textAlign,
      textScaler: effectiveScaler,
    );

    if (config.strokeStyle != null) {
      textWidget = Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Text(
            text,
            style: config.strokeStyle,
            textAlign: config.textAlign,
            textScaler: effectiveScaler,
          ),
          textWidget,
        ],
      );
    }

    if (widget.enableDragSubtitle) {
      textWidget = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: (details) {
          setState(() {
            _dragBottomDelta = (_dragBottomDelta - details.delta.dy).clamp(
              -config.padding.bottom,
              200.0 - config.padding.bottom,
            );
          });
        },
        onVerticalDragEnd: (_) {
          final updated = config.padding.copyWith(
            bottom: (config.padding.bottom + _dragBottomDelta).clamp(
              0.0,
              200.0,
            ),
          );
          setState(() => _dragBottomDelta = 0.0);
          widget.onUpdatePadding?.call(updated);
        },
        onVerticalDragCancel: () {
          setState(() {
            _dragBottomDelta = 0.0;
          });
        },
        child: textWidget,
      );
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(padding: effectivePadding, child: textWidget),
    );
  }
}
