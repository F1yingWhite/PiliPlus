/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:ui' as ui;

import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/rendering.dart' show BoxHitTestEntry;
import 'package:material_ui/material_ui.dart';

@immutable
sealed class BaseSegment {
  final double end;

  const BaseSegment({
    required this.end,
  });
}

@immutable
class Segment extends BaseSegment {
  final double start;
  final Color color;

  const Segment({
    required this.start,
    required super.end,
    required this.color,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is Segment) {
      return start == other.start && end == other.end && color == other.color;
    }
    return false;
  }

  @override
  int get hashCode => Object.hash(start, end, color);
}

@immutable
class ViewPointSegment extends BaseSegment {
  final String? title;
  final String? url;
  final int? from;
  final int? to;

  const ViewPointSegment({
    required super.end,
    this.title,
    this.url,
    this.from,
    this.to,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is ViewPointSegment) {
      return end == other.end &&
          title == other.title &&
          url == other.url &&
          from == other.from &&
          to == other.to;
    }
    return false;
  }

  @override
  int get hashCode => Object.hash(end, title, url, from, to);
}

class SegmentProgressBar extends BaseSegmentProgressBar<Segment> {
  const SegmentProgressBar({
    super.key,
    super.height,
    required super.segments,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderProgressBar(
      height: height,
      segments: segments,
    );
  }
}

class RenderProgressBar extends BaseRenderProgressBar<Segment> {
  RenderProgressBar({
    required super.height,
    required super.segments,
  });

  final Paint _paint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(PaintingContext context, Offset offset) {
    final size = this.size;
    final canvas = context.canvas;

    for (final segment in segments) {
      _paint.color = segment.color;
      final segmentStart = offset.dx + segment.start * size.width;
      final segmentEnd = offset.dx + segment.end * size.width;

      if (segmentEnd > segmentStart ||
          (segmentEnd == segmentStart && segmentStart > 0)) {
        canvas.drawRect(
          Rect.fromLTRB(
            segmentStart,
            offset.dy,
            segmentEnd == segmentStart ? segmentStart + 2 : segmentEnd,
            size.height + offset.dy,
          ),
          _paint,
        );
      }
    }
  }
}

class ViewPointSegmentProgressBar
    extends BaseSegmentProgressBar<ViewPointSegment> {
  const ViewPointSegmentProgressBar({
    super.key,
    super.height,
    required super.segments,
    this.onSeek,
  });

  final ValueSetter<Duration>? onSeek;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderViewPointProgressBar(
      height: height,
      segments: segments,
      onSeek: onSeek,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderViewPointProgressBar renderObject,
  ) {
    renderObject
      ..height = height
      ..segments = segments
      ..onSeek = onSeek;
  }
}

class RenderViewPointProgressBar
    extends BaseRenderProgressBar<ViewPointSegment> {
  RenderViewPointProgressBar({
    required super.height,
    required super.segments,
    ValueSetter<Duration>? onSeek,
  }) : _onSeek = onSeek {
    if (onSeek != null) {
      _tapGestureRecognizer = TapGestureRecognizer()..onTapUp = _onTapUp;
    }
  }

  final Paint _bgPaint = Paint()
    ..style = PaintingStyle.fill
    ..color = Colors.grey[600]!.withValues(alpha: 0.45);
  final Paint _dividerPaint = Paint()
    ..style = PaintingStyle.fill
    ..color = Colors.black.withValues(alpha: 0.5);

  List<ui.Paragraph?>? _cachedParagraphs;

  static const double _barHeight = 15.0;
  static const double _dividerWidth = 2.0;
  static const double _fontSize = 10.0;

  void _disposeParagraphCache() {
    if (_cachedParagraphs case final list?) {
      for (final p in list) {
        p?.dispose();
      }
      _cachedParagraphs = null;
    }
  }

  List<ui.Paragraph?> _ensureParagraphCache() {
    if (_cachedParagraphs case final cached?) {
      return cached;
    }
    final list = List<ui.Paragraph?>.generate(
      segments.length,
      (i) {
        final title = segments[i].title;
        if (title == null || title.isEmpty) return null;
        return _getParagraph(title, _fontSize);
      },
      growable: false,
    );
    _cachedParagraphs = list;
    return list;
  }

  @override
  set segments(List<ViewPointSegment> value) {
    if (listEquals(segments, value)) return;
    _disposeParagraphCache();
    super.segments = value;
  }

  @override
  void performLayout() {
    size = constraints.constrainDimensions(
      constraints.maxWidth,
      _barHeight,
    );
  }

  static ui.Paragraph _getParagraph(String title, double size) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textDirection: .ltr,
              strutStyle: ui.StrutStyle(
                leading: 0,
                height: 1,
                fontSize: size,
              ),
            ),
          )
          ..pushStyle(.new(color: Colors.white, fontSize: size, height: 1))
          ..addText(title);
    return builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final size = this.size;
    final canvas = context.canvas;

    if (offset != .zero) {
      canvas
        ..save()
        ..translate(offset.dx, offset.dy);
    }

    assert(segments.isSortedBy((i) => i.end));

    canvas.drawRect(
      Rect.fromLTRB(0, 0, size.width, _barHeight),
      _bgPaint,
    );

    final paragraphs = _ensureParagraphCache();

    double prevEnd = 0.0;
    for (int i = 0; i < segments.length; i++) {
      final segment = segments[i];
      final segmentEnd = segment.end * size.width;
      canvas.drawRect(
        Rect.fromLTRB(
          segmentEnd,
          0,
          segmentEnd + _dividerWidth,
          _barHeight + height,
        ),
        _dividerPaint,
      );
      final paragraph = paragraphs[i];
      if (paragraph != null) {
        final segmentWidth = segmentEnd - prevEnd;
        if (segmentWidth > 0) {
          final textWidth = paragraph.maxIntrinsicWidth;
          final textHeight = paragraph.height;

          final isOverflow = textWidth > segmentWidth;
          final Offset textOffset;
          if (isOverflow) {
            final scale = segmentWidth / textWidth;
            canvas
              ..save()
              ..translate(prevEnd, (_barHeight - textHeight * scale) / 2)
              ..scale(scale);
            textOffset = Offset.zero;
          } else {
            textOffset = Offset(
              (segmentWidth - textWidth) / 2 + prevEnd,
              (_barHeight - textHeight) / 2,
            );
          }
          canvas.drawParagraph(paragraph, textOffset);
          if (isOverflow) {
            canvas.restore();
          }
        }
      }
      prevEnd = segmentEnd + _dividerWidth;
    }
    if (offset != .zero) canvas.restore();
  }

  ValueSetter<Duration>? _onSeek;
  set onSeek(ValueSetter<Duration>? value) {
    if (_onSeek == value) {
      return;
    }
    _onSeek = value;
    if (value != null) {
      _tapGestureRecognizer ??= TapGestureRecognizer()..onTapUp = _onTapUp;
    } else {
      _tapGestureRecognizer
        ?..onTapUp = null
        ..dispose();
      _tapGestureRecognizer = null;
    }
  }

  TapGestureRecognizer? _tapGestureRecognizer;

  @override
  void dispose() {
    _disposeParagraphCache();
    _onSeek = null;
    _tapGestureRecognizer
      ?..onTapUp = null
      ..dispose();
    _tapGestureRecognizer = null;
    super.dispose();
  }

  @override
  bool hitTestSelf(Offset position) => _onSeek != null;

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {
    if (event is PointerDownEvent) {
      _tapGestureRecognizer?.addPointer(event);
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  void _onTapUp(TapUpDetails details) {
    if (size.width <= 0 || _segments.isEmpty) return;
    try {
      final seg = details.localPosition.dx / size.width;
      final idx = _segments.lowerBoundByKey((i) => i.end, seg);
      if (idx >= _segments.length) return;
      final item = _segments[idx];
      if (item.from case final from?) {
        _onSeek?.call(Duration(seconds: from));
      }
      // if (kDebugMode) debugPrint('${item.title},,${item.from}');
    } catch (_) {}
  }
}

abstract class BaseSegmentProgressBar<T extends BaseSegment>
    extends LeafRenderObjectWidget {
  const BaseSegmentProgressBar({
    super.key,
    this.height = 3.5,
    required this.segments,
  });

  final double height;
  final List<T> segments;

  @override
  void updateRenderObject(
    BuildContext context,
    BaseRenderProgressBar renderObject,
  ) {
    renderObject
      ..height = height
      ..segments = segments;
  }
}

class BaseRenderProgressBar<T extends BaseSegment> extends RenderBox {
  BaseRenderProgressBar({
    required this._height,
    required this._segments,
  });

  double _height;
  double get height => _height;
  set height(double value) {
    if (_height == value) return;
    _height = value;
    markNeedsLayout();
  }

  List<T> _segments;
  List<T> get segments => _segments;
  set segments(List<T> value) {
    if (listEquals(_segments, value)) return;
    _segments = value;
    markNeedsPaint();
  }

  @override
  void performLayout() {
    size = constraints.constrainDimensions(constraints.maxWidth, height);
  }
}
