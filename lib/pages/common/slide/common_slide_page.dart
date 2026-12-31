import 'package:PiliPlus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/gestures.dart' show HorizontalDragGestureRecognizer;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

abstract class CommonSlidePage extends StatefulWidget {
  const CommonSlidePage({super.key, this.enableSlide = true});

  final bool enableSlide;
}

mixin CommonSlideMixin<T extends CommonSlidePage> on State<T>, TickerProvider {
  static const double offset = 30.0;
  double? _downDx;

  double get width {
    if (!mounted) return 0.0;
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      return box.size.width;
    }
    return 0.0;
  }

  double _maxWidth = 0;

  late bool _isRTL = false;
  late final bool enableSlide;
  late final AnimationController _animController;
  SlideDragGestureRecognizer? _slideDragGestureRecognizer;

  static bool slideDismissReplyPage = Pref.slideDismissReplyPage;

  bool isTabBarDxAllowed(double dx) {
    _maxWidth = width;
    return enableSlide
        ? dx > CommonSlideMixin.offset &&
              dx < _maxWidth - CommonSlideMixin.offset
        : true;
  }

  bool _isSlideDxAllowed(double dx) {
    _maxWidth = width;
    if (_maxWidth <= 0) return false;
    final isLTR = dx <= offset;
    final isRTL = dx >= _maxWidth - offset;
    if (isLTR || isRTL) {
      _isRTL = isRTL;
      return true;
    }
    return false;
  }

  TabBarDragGestureRecognizer horizontalDragGestureRecognizer() {
    return TabBarDragGestureRecognizer(isDxAllowed: isTabBarDxAllowed);
  }

  late ThemeData theme;

  @override
  void initState() {
    super.initState();
    enableSlide = widget.enableSlide && slideDismissReplyPage;
    if (enableSlide) {
      _animController = AnimationController(
        vsync: this,
        reverseDuration: const Duration(milliseconds: 240),
      );
      _slideDragGestureRecognizer =
          SlideDragGestureRecognizer(isDxAllowed: _isSlideDxAllowed)
            ..onStart = _onDragStart
            ..onUpdate = _onDragUpdate
            ..onEnd = _onDragEnd
            ..onCancel = _onDragEnd;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
  }

  @override
  void dispose() {
    if (enableSlide) {
      _animController.dispose();
      _slideDragGestureRecognizer?.dispose();
      _slideDragGestureRecognizer = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (enableSlide) {
      return AnimatedBuilder(
        animation: _animController,
        builder: (context, child) => FractionalTranslation(
          translation: Offset(0, _animController.value),
          child: child,
        ),
        child: RepaintBoundary(child: buildPage()),
      );
    }
    return buildPage();
  }

  Widget buildPage();

  Widget buildList() => throw UnimplementedError();

  void _onDragEnd([_]) {
    if (_downDx == null) return;
    final dx = _downDx!;
    if (_animController.value * _maxWidth + (_isRTL ? (_maxWidth - dx) : dx) >=
        100) {
      Get.back();
    } else {
      _animController.animateBack(0, curve: Curves.easeOutCubic);
    }
    _downDx = null;
  }

  void _onDragStart(DragStartDetails details) {
    _downDx = details.localPosition.dx;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final from = _downDx;
    if (from == null || _maxWidth <= 0) return;
    final to = details.localPosition.dx;
    _animController.value = clampDouble(
      (_isRTL ? from - to : to - from) / _maxWidth,
      0.0,
      1.0,
    );
  }

  Widget slideList() => Listener(
    onPointerDown: (event) => _slideDragGestureRecognizer?.addPointer(event),
    child: buildList(),
  );
}

typedef IsDxAllowed = bool Function(double dx);

class SlideDragGestureRecognizer extends HorizontalDragGestureRecognizer {
  SlideDragGestureRecognizer({
    super.debugOwner,
    super.supportedDevices,
    super.allowedButtonsFilter,
    required this.isDxAllowed,
  });

  final IsDxAllowed isDxAllowed;

  @override
  bool isPointerAllowed(PointerEvent event) {
    return isDxAllowed(event.localPosition.dx) && super.isPointerAllowed(event);
  }
}

class TabBarDragGestureRecognizer
    extends CustomHorizontalDragGestureRecognizer {
  TabBarDragGestureRecognizer({
    super.debugOwner,
    super.supportedDevices,
    super.allowedButtonsFilter,
    required this.isDxAllowed,
  });

  final IsDxAllowed isDxAllowed;

  @override
  bool isPointerAllowed(PointerEvent event) {
    return isDxAllowed(event.localPosition.dx) && super.isPointerAllowed(event);
  }
}
