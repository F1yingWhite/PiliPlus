import 'package:PiliPlus/utils/page_utils.dart';
import 'package:flutter/gestures.dart'
    show
        TapGestureRecognizer,
        HitTestTarget,
        LongPressGestureRecognizer,
        HitTestEntry;
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        BoxHitTestEntry,
        HitTestEntry,
        RenderObjectWithChildMixin;
import 'package:flutter/widgets.dart';

// ignore: camel_case_types
enum TriggerMode_ { longPress, tap, mouse }

class CustomTooltip extends StatefulWidget {
  const CustomTooltip({
    super.key,
    this.jumpUrl,
    required this.color,
    this.borderColor,
    required this.shadow,
    required this.child,
    required this.triggerMode,
    required this.overlayWidget,
  });

  final Widget child;
  final Color color;
  final Color? borderColor;
  final Color shadow;
  final String? jumpUrl;
  final ValueGetter<Widget> overlayWidget;
  final TriggerMode_ triggerMode;

  @override
  State<CustomTooltip> createState() => _CustomTooltipState();
}

class _CustomTooltipState extends State<CustomTooltip> {
  final OverlayPortalController _overlayController = OverlayPortalController();

  LongPressGestureRecognizer? _longPressRecognizer;
  LongPressGestureRecognizer get longPressRecognizer =>
      _longPressRecognizer ??= LongPressGestureRecognizer()
        ..onLongPress = _scheduleShowTooltip;

  TapGestureRecognizer? _tapGestureRecognizer;
  TapGestureRecognizer get tapGestureRecognizer =>
      _tapGestureRecognizer ??= TapGestureRecognizer()
        ..onTap = _scheduleShowTooltip;

  void _scheduleShowTooltip([_]) {
    _overlayController.show();
  }

  void _scheduleDismissTooltip([_]) {
    _overlayController.hide();
  }

  void _handlePointerDown(PointerDownEvent event) {
    assert(mounted);
    switch (widget.triggerMode) {
      case .longPress:
        longPressRecognizer.addPointer(event);
      case .tap:
        tapGestureRecognizer.addPointer(event);
      case .mouse:
        throw UnimplementedError();
    }
  }

  Widget _buildCustomTooltipOverlay(
    BuildContext context,
    OverlayChildLayoutInfo layoutInfo,
  ) {
    final target = MatrixUtils.transformPoint(
      layoutInfo.childPaintTransform,
      layoutInfo.childSize.topCenter(const Offset(0, -3)),
    );
    final _CustomTooltipOverlay overlayChild = _CustomTooltipOverlay(
      color: widget.color,
      borderColor: widget.borderColor,
      shadow: widget.shadow,
      jumpUrl: widget.jumpUrl,
      target: target,
      childSize: layoutInfo.childSize,
      onDismiss: switch (widget.triggerMode) {
        .longPress || .tap => _scheduleDismissTooltip,
        .mouse => null,
      },
      overlayWidget: widget.overlayWidget,
    );
    return SelectionContainer.maybeOf(context) == null
        ? overlayChild
        : SelectionContainer.disabled(child: overlayChild);
  }

  @protected
  @override
  void dispose() {
    _longPressRecognizer
      ?..onLongPress = null
      ..dispose();
    _longPressRecognizer = null;
    _tapGestureRecognizer
      ?..onTap = null
      ..dispose();
    _tapGestureRecognizer = null;
    super.dispose();
  }

  @protected
  @override
  Widget build(BuildContext context) {
    final result = switch (widget.triggerMode) {
      .longPress || .tap => Listener(
        onPointerDown: _handlePointerDown,
        behavior: HitTestBehavior.opaque,
        child: widget.child,
      ),
      .mouse => MouseRegion(
        cursor: MouseCursor.defer,
        onEnter: _scheduleShowTooltip,
        onExit: _scheduleDismissTooltip,
        child: widget.child,
      ),
    };
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _overlayController,
      overlayChildBuilder: _buildCustomTooltipOverlay,
      child: result,
    );
  }
}

class _CustomTooltipOverlay extends StatelessWidget {
  const _CustomTooltipOverlay({
    this.jumpUrl,
    required this.color,
    this.borderColor,
    required this.shadow,
    required this.target,
    required this.childSize,
    required this.onDismiss,
    required this.overlayWidget,
  });

  final Color color;
  final Color? borderColor;
  final Color shadow;
  final String? jumpUrl;
  final Offset target;
  final Size childSize;
  final VoidCallback? onDismiss;
  final ValueGetter<Widget> overlayWidget;

  @override
  Widget build(BuildContext context) {
    return _ToolTip(
      color: color,
      borderColor: borderColor,
      shadow: shadow,
      jumpUrl: jumpUrl,
      target: target,
      childSize: childSize,
      preferBelow: false,
      onDismiss: onDismiss,
      child: overlayWidget(),
    );
  }
}

class _ToolTip extends SingleChildRenderObjectWidget {
  const _ToolTip({
    required Widget super.child,
    this.jumpUrl,
    this.onDismiss,
    required this.color,
    this.borderColor,
    required this.shadow,
    required this.target,
    required this.childSize,
    required this.preferBelow,
  });

  final String? jumpUrl;
  final VoidCallback? onDismiss;
  final Color color;
  final Color? borderColor;
  final Color shadow;
  final Offset target;
  final Size childSize;
  final bool preferBelow;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderToolTip(
      color: color,
      borderColor: borderColor,
      shadow: shadow,
      jumpUrl: jumpUrl,
      onDismiss: onDismiss,
      target: target,
      childSize: childSize,
    );
  }

  @override
  void updateRenderObject(BuildContext context, _RenderToolTip renderObject) {
    renderObject
      ..color = color
      ..borderColor = borderColor
      ..shadow = shadow
      ..target = target
      ..childSize = childSize
      ..jumpUrl = jumpUrl
      ..onDismiss = onDismiss;
  }
}

class _RenderToolTip extends RenderBox
    with RenderObjectWithChildMixin<RenderBox> {
  _RenderToolTip({
    this._jumpUrl,
    this.onDismiss,
    required Color color,
    Color? borderColor,
    required this._shadow,
    required this._target,
    required this._childSize,
  }) : _color = color,
       _borderColor = borderColor,
       _paint = Paint()..color = color {
    if (borderColor != null) {
      _rrectBorderPaint = Paint()
        ..style = .stroke
        ..strokeWidth = 0.6
        ..color = borderColor;
    }
    _updateTapRecognizer();
  }

  static final Paint _borderPaint = Paint()
    ..style = .stroke
    ..color = const Color(0x1F9E9E9E);

  final Paint _paint;
  Paint? _rrectBorderPaint;

  Offset? _cachedPaintOffset;
  RRect? _cachedRRect;
  Path? _cachedRRectPath;
  Path? _cachedArrowPath;

  VoidCallback? onDismiss;

  String? _jumpUrl;
  String? get jumpUrl => _jumpUrl;
  set jumpUrl(String? value) {
    if (_jumpUrl == value) return;
    _jumpUrl = value;
    _updateTapRecognizer();
  }

  late bool _isChildHit = false;
  TapGestureRecognizer? _tapGestureRecognizer;

  void _handleTap() {
    onDismiss?.call();
    if (_jumpUrl case final url? when url.isNotEmpty) {
      PageUtils.handleWebview(url);
    }
  }

  void _updateTapRecognizer() {
    if (_jumpUrl != null && _jumpUrl!.isNotEmpty) {
      _tapGestureRecognizer ??= TapGestureRecognizer()..onTap = _handleTap;
    } else {
      _tapGestureRecognizer
        ?..onTap = null
        ..dispose();
      _tapGestureRecognizer = null;
    }
  }

  @override
  bool hitTestSelf(Offset position) => onDismiss != null;

  @override
  void handleEvent(PointerEvent event, HitTestEntry<HitTestTarget> entry) {
    if (event is PointerDownEvent) {
      if (_isChildHit) {
        _tapGestureRecognizer?.addPointer(event);
      } else {
        onDismiss?.call();
      }
    }
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (onDismiss != null) {
      _isChildHit = child!.size.contains(position - _offset);
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _tapGestureRecognizer
      ?..onTap = null
      ..dispose();
    _tapGestureRecognizer = null;
    super.dispose();
  }

  Size _childSize;
  Size get childSize => _childSize;
  set childSize(Size value) {
    if (_childSize == value) return;
    _childSize = value;
    markNeedsLayout();
  }

  Color _color;
  Color get color => _color;
  set color(Color value) {
    if (_color == value) return;
    _color = value;
    _paint.color = value;
    markNeedsPaint();
  }

  Color? _borderColor;
  Color? get borderColor => _borderColor;
  set borderColor(Color? value) {
    if (_borderColor == value) return;
    _borderColor = value;
    if (value == null) {
      _rrectBorderPaint = null;
    } else {
      (_rrectBorderPaint ??= Paint()
            ..style = .stroke
            ..strokeWidth = 0.6)
          .color = value;
    }
    markNeedsPaint();
  }

  Color _shadow;
  Color get shadow => _shadow;
  set shadow(Color value) {
    if (_shadow == value) return;
    _shadow = value;
    markNeedsPaint();
  }

  Offset _target;
  Offset get target => _target;
  set target(Offset value) {
    if (_target == value) return;
    _target = value;
    markNeedsLayout();
  }

  bool _invert = false;
  Offset _offset = .zero;
  static const indicatorSize = Size(14, 8);

  @override
  void performLayout() {
    size = constraints.constrain(constraints.biggest);

    final overlaySize =
        (child!..layout(constraints.loosen(), parentUsesSize: true)).size;

    const margin = 10.0;
    if (target.dy < indicatorSize.height + overlaySize.height + margin) {
      _invert = true;
      final target_ = target.translate(0, _childSize.height + 6);
      final offset = positionDependentBox(
        size: size,
        childSize: overlaySize,
        target: target_,
        preferBelow: true,
        margin: margin,
      );
      _offset = Offset(offset.dx, offset.dy + indicatorSize.height - 1);
    } else {
      _invert = false;
      final offset = positionDependentBox(
        size: size,
        childSize: overlaySize,
        target: target,
        preferBelow: false,
        margin: margin,
      );
      _offset = Offset(offset.dx, offset.dy - indicatorSize.height + 1);
    }
    _cachedRRect = null;
    _cachedRRectPath = null;
    _cachedArrowPath = null;
  }

  void _ensureGeometry(Offset paintOffset, Size overlaySize) {
    if (_cachedRRect != null && _cachedPaintOffset == paintOffset) {
      return;
    }
    _cachedPaintOffset = paintOffset;
    final rrect = RRect.fromRectAndRadius(
      paintOffset & overlaySize,
      const .circular(8),
    );
    _cachedRRect = rrect;
    _cachedRRectPath = Path()..addRRect(rrect);

    if (_invert) {
      final offset_ = Offset(
        target.dx - indicatorSize.width / 2,
        paintOffset.dy - indicatorSize.height,
      );
      _cachedArrowPath = Path()
        ..moveTo(offset_.dx, offset_.dy + indicatorSize.height)
        ..lineTo(offset_.dx + indicatorSize.width / 2, offset_.dy)
        ..lineTo(
          offset_.dx + indicatorSize.width,
          offset_.dy + indicatorSize.height,
        );
    } else {
      final offset_ = Offset(
        target.dx - indicatorSize.width / 2,
        paintOffset.dy + overlaySize.height - 1,
      );
      _cachedArrowPath = Path()
        ..moveTo(offset_.dx, offset_.dy)
        ..lineTo(
          offset_.dx + indicatorSize.width / 2,
          offset_.dy + indicatorSize.height,
        )
        ..lineTo(offset_.dx + indicatorSize.width, offset_.dy);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    offset += _offset;

    _ensureGeometry(offset, child!.size);
    final rrect = _cachedRRect!;
    final rrectPath = _cachedRRectPath!;
    final arrowPath = _cachedArrowPath!;

    canvas
      ..drawShadow(rrectPath, shadow, 2, true)
      ..drawRRect(rrect, _paint);

    if (_rrectBorderPaint case final rrectBorderPaint?) {
      canvas.drawRRect(rrect, rrectBorderPaint);
    }

    if (_invert) {
      canvas
        ..drawPath(arrowPath, _paint)
        ..drawPath(arrowPath, _rrectBorderPaint ?? _borderPaint);
    } else {
      canvas
        ..drawShadow(arrowPath, shadow, 2, true)
        ..drawPath(arrowPath, _paint);
    }

    context.paintChild(child!, offset);
  }
}
