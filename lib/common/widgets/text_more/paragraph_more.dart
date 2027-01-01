import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/rendering.dart'
    show
        Size,
        Color,
        Offset,
        TextSpan,
        TextStyle,
        InlineSpan,
        TextScaler,
        TextPainter,
        VoidCallback,
        HitTestEntry,
        RenderParagraph,
        PaintingContext,
        BoxHitTestResult,
        RenderComparison;

class RenderParagraphMore extends RenderParagraph {
  RenderParagraphMore(
    super.text, {
    super.textAlign,
    required super.textDirection,
    super.softWrap,
    super.overflow,
    super.textScaler,
    super.maxLines,
    super.locale,
    super.strutStyle,
    super.textWidthBasis,
    super.textHeightBehavior,
    super.hyphens,
    super.children,
    super.selectionColor,
    super.registrar,
    required this._primary,
    this._onShowMore,
  });

  Color _primary;

  VoidCallback? _onShowMore;
  set onShowMore(VoidCallback? onShowMore) {
    if (_onShowMore != onShowMore) {
      _onShowMore = onShowMore;
      if (onShowMore != null) {
        (_tapGestureRecognizer ??= TapGestureRecognizer()).onTap = onShowMore;
      } else {
        _tapGestureRecognizer?.dispose();
        _tapGestureRecognizer = null;
      }
      if (_morePainter != null) {
        _morePainter!.text = _moreTextSpan();
        _layoutMorePainter(_lastMoreMaxWidth ?? double.infinity);
      }
    }
  }

  TapGestureRecognizer? _tapGestureRecognizer;

  TextSpan _moreTextSpan([TextStyle? style]) => TextSpan(
    style:
        (style ?? text.style)?.copyWith(color: _primary) ??
        TextStyle(color: _primary),
    text: '查看更多',
    recognizer: _tapGestureRecognizer,
  );
  TextPainter? _morePainter;
  double? _lastMoreMaxWidth;

  bool didOverflowHeight = false;

  void _layoutMorePainter(double maxWidth) {
    _morePainter!.layout(maxWidth: maxWidth);
    _lastMoreMaxWidth = maxWidth;
  }

  void _disposeMorePainter() {
    if (_morePainter != null) {
      _morePainter!.dispose();
      _morePainter = null;
      _lastMoreMaxWidth = null;
    }
  }

  @override
  set textScaler(TextScaler value) {
    if (textPainter.textScaler == value) {
      return;
    }
    if (_morePainter != null) {
      _morePainter!.textScaler = value;
      _layoutMorePainter(_lastMoreMaxWidth ?? double.infinity);
    }
    super.textScaler = value;
  }

  void setText(({InlineSpan text, Color primary}) params) {
    final newText = params.text;
    _primary = params.primary;
    if (_morePainter != null) {
      final textSpan = _moreTextSpan(newText.style);
      switch (_morePainter!.text!.compareTo(textSpan)) {
        case RenderComparison.paint:
        case RenderComparison.layout:
          _morePainter!.text = textSpan;
          _layoutMorePainter(_lastMoreMaxWidth ?? double.infinity);
          markNeedsPaint();
        default:
      }
    }
    super.text = newText;
  }

  @override
  void performLayout() {
    super.performLayout();

    if (didOverflowHeight = textPainter.didExceedMaxLines) {
      if (_onShowMore != null) {
        _tapGestureRecognizer ??= TapGestureRecognizer()..onTap = _onShowMore;
      }
      final maxWidth = constraints.maxWidth;
      if (_morePainter == null) {
        _morePainter = TextPainter(
          text: _moreTextSpan(),
          textDirection: textDirection,
          textScaler: textScaler,
          locale: locale,
        );
        _layoutMorePainter(maxWidth);
      } else if (_lastMoreMaxWidth != maxWidth) {
        _layoutMorePainter(maxWidth);
      }
      size = Size(
        size.width,
        constraints.constrainHeight(size.height + _morePainter!.height),
      );
    } else {
      _disposeMorePainter();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);

    if (didOverflowHeight) {
      _morePainter?.paint(
        context.canvas,
        offset + Offset(0, textPainter.height),
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (!didOverflowHeight) {
      return super.hitTestChildren(result, position: position);
    }
    if (_tapGestureRecognizer != null) {
      if (_morePainter != null) {
        if (position.dx < _morePainter!.width) {
          final height = textPainter.height;
          if (position.dy > height &&
              position.dy < height + _morePainter!.height) {
            result.add(HitTestEntry(_morePainter!.text as TextSpan));
            return true;
          }
        }
      }
    }
    return super.hitTestChildren(result, position: position);
  }

  @override
  void dispose() {
    _tapGestureRecognizer?.dispose();
    _tapGestureRecognizer = null;
    _disposeMorePainter();
    super.dispose();
  }
}
