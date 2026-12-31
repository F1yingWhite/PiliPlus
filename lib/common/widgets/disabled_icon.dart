import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

class DisabledIcon extends SingleChildRenderObjectWidget {
  const DisabledIcon({
    super.key,
    required Widget super.child,
    this.disable = false,
    this.color,
    this.iconSize,
    this.lineLengthScale = 0.9,
    this.strokeCap = .butt,
  });

  final bool disable;
  final Color? color;
  final double? iconSize;
  final StrokeCap strokeCap;
  final double lineLengthScale;

  Icon? get _icon => child is Icon ? child as Icon : null;

  @override
  RenderObject createRenderObject(BuildContext context) {
    late final iconTheme = IconTheme.of(context);
    final icon = _icon;
    return RenderMaskedIcon(
      disable: disable,
      iconSize: iconSize ?? icon?.size ?? iconTheme.size ?? 24.0,
      color: color ?? icon?.color ?? iconTheme.color!,
      strokeCap: strokeCap,
      lineLengthScale: lineLengthScale,
    );
  }

  @override
  void updateRenderObject(BuildContext context, RenderMaskedIcon renderObject) {
    late final iconTheme = IconTheme.of(context);
    final icon = _icon;
    renderObject
      ..disable = disable
      ..iconSize = iconSize ?? icon?.size ?? iconTheme.size ?? 24.0
      ..color = color ?? icon?.color ?? iconTheme.color!
      ..strokeCap = strokeCap
      ..lineLengthScale = lineLengthScale;
  }
}

class RenderMaskedIcon extends RenderProxyBox {
  RenderMaskedIcon({
    required this._disable,
    required this._iconSize,
    required this._color,
    required this._strokeCap,
    required this._lineLengthScale,
  });

  bool _disable;
  bool get disable => _disable;
  set disable(bool value) {
    if (_disable == value) return;
    _disable = value;
    markNeedsPaint();
  }

  double _iconSize;
  double get iconSize => _iconSize;
  set iconSize(double value) {
    if (_iconSize == value) return;
    _iconSize = value;
    markNeedsPaint();
  }

  Color _color;
  Color get color => _color;
  set color(Color value) {
    if (_color == value) return;
    _color = value;
    markNeedsPaint();
  }

  StrokeCap _strokeCap;
  StrokeCap get strokeCap => _strokeCap;
  set strokeCap(StrokeCap value) {
    if (_strokeCap == value) return;
    _strokeCap = value;
    markNeedsPaint();
  }

  double _lineLengthScale;
  double get lineLengthScale => _lineLengthScale;
  set lineLengthScale(double value) {
    if (_lineLengthScale == value) return;
    _lineLengthScale = value;
    markNeedsPaint();
  }

  final Paint _linePaint = Paint();

  Size? _cachedSize;
  double? _cachedIconSize;
  double? _cachedLineLengthScale;
  Path? _cachedClipPath;
  double _cachedStrokeWidth = 0;
  Offset _cachedLineStart = Offset.zero;
  Offset _cachedLineEnd = Offset.zero;

  void _ensureGeometryCache() {
    final currentSize = size;
    if (_cachedClipPath != null &&
        _cachedSize == currentSize &&
        _cachedIconSize == _iconSize &&
        _cachedLineLengthScale == _lineLengthScale) {
      return;
    }

    var rectOffset = Offset.zero;
    var boxSize = currentSize;
    final exceedWidth = boxSize.width > _iconSize;
    final exceedHeight = boxSize.height > _iconSize;
    if (exceedWidth || exceedHeight) {
      final dx = exceedWidth ? (boxSize.width - _iconSize) / 2.0 : 0.0;
      final dy = exceedHeight ? (boxSize.height - _iconSize) / 2.0 : 0.0;
      boxSize = Size.square(_iconSize);
      rectOffset = Offset(dx, dy);
    } else if (boxSize.width < _iconSize && boxSize.height < _iconSize) {
      boxSize = Size.square(_iconSize);
    }

    final strokeWidth = boxSize.width / 12;
    final rect = rectOffset & boxSize;
    final sqrt2Width = strokeWidth * sqrt2; // rotate pi / 4

    _cachedClipPath = Path.combine(
      PathOperation.union,
      Path() // bottom
        ..moveTo(rect.left, rect.bottom)
        ..lineTo(rect.left, rect.top + sqrt2Width)
        ..lineTo(rect.right - sqrt2Width, rect.bottom)
        ..close(),
      Path() // top
        ..moveTo(rect.right, rect.top)
        ..lineTo(rect.right, rect.bottom - sqrt2Width)
        ..lineTo(rect.left + sqrt2Width, rect.top)
        ..close(),
    );

    final strokeOffset = strokeWidth * sqrt1_2 / 2;
    final lineRect = rect
        .translate(-strokeOffset, strokeOffset)
        .deflate(boxSize.width * _lineLengthScale);
    _cachedStrokeWidth = strokeWidth;
    _cachedLineStart = lineRect.topLeft;
    _cachedLineEnd = lineRect.bottomRight;
    _cachedSize = currentSize;
    _cachedIconSize = _iconSize;
    _cachedLineLengthScale = _lineLengthScale;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!disable) {
      return super.paint(context, offset);
    }

    _ensureGeometryCache();

    final canvas = context.canvas;

    if (offset != Offset.zero) {
      canvas
        ..save()
        ..translate(offset.dx, offset.dy)
        ..clipPath(_cachedClipPath!, doAntiAlias: false)
        ..translate(-offset.dx, -offset.dy);
    } else {
      canvas
        ..save()
        ..clipPath(_cachedClipPath!, doAntiAlias: false);
    }
    super.paint(context, offset);
    canvas.restore();

    _linePaint
      ..color = _color
      ..strokeWidth = _cachedStrokeWidth
      ..strokeCap = _strokeCap;

    canvas.drawLine(
      _cachedLineStart + offset,
      _cachedLineEnd + offset,
      _linePaint,
    );
  }
}
