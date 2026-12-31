import 'dart:ui' as ui show Hyphens, TextHeightBehavior;

import 'package:PiliPlus/common/widgets/selection_text.dart';
import 'package:PiliPlus/common/widgets/text_ellipsis/text_ellipsis.dart';
import 'package:PiliPlus/common/widgets/text_more/text_more.dart';
import 'package:flutter/gestures.dart' show GestureRecognizer;
import 'package:material_ui/material_ui.dart';

/// Recursively traverses [span] and disposes every unique non-null
/// [GestureRecognizer] attached to any [TextSpan] in the tree.
///
/// [WidgetSpan] and other [PlaceholderSpan] nodes are safely skipped.
void disposeInlineSpanRecognizers(InlineSpan? span) {
  if (span == null) return;
  Set<GestureRecognizer>? disposed;
  span.visitChildren((InlineSpan child) {
    if (child is TextSpan) {
      final recognizer = child.recognizer;
      if (recognizer != null &&
          (disposed ??= Set<GestureRecognizer>.identity()).add(recognizer)) {
        recognizer.dispose();
      }
    }
    return true;
  });
}

/// Disposes every unique [GestureRecognizer] in [oldSpan] that is no longer
/// referenced anywhere in [newSpan].
void _disposeReplacedSpanRecognizers(
  InlineSpan? oldSpan,
  InlineSpan? newSpan,
) {
  if (oldSpan == null || identical(oldSpan, newSpan)) return;
  if (newSpan == null) {
    disposeInlineSpanRecognizers(oldSpan);
    return;
  }
  Set<GestureRecognizer>? seen;
  newSpan.visitChildren((InlineSpan child) {
    if (child is TextSpan) {
      final recognizer = child.recognizer;
      if (recognizer != null) {
        (seen ??= Set<GestureRecognizer>.identity()).add(recognizer);
      }
    }
    return true;
  });
  oldSpan.visitChildren((InlineSpan child) {
    if (child is TextSpan) {
      final recognizer = child.recognizer;
      if (recognizer != null &&
          (seen ??= Set<GestureRecognizer>.identity()).add(recognizer)) {
        recognizer.dispose();
      }
    }
    return true;
  });
}

/// A lightweight lifecycle scope that owns the [GestureRecognizer]s attached to
/// [textSpan] and disposes them whenever [textSpan] is replaced or the widget
/// is unmounted.
///
/// Use this when wrapping custom rich-text widgets not covered by
/// [ManagedRichText]'s built-in constructors.
class SpanRecognizerScope extends StatefulWidget {
  const SpanRecognizerScope({
    super.key,
    required this.textSpan,
    required this.builder,
  });

  final InlineSpan textSpan;
  final Widget Function(BuildContext context, InlineSpan textSpan) builder;

  @override
  State<SpanRecognizerScope> createState() => _SpanRecognizerScopeState();
}

class _SpanRecognizerScopeState extends State<SpanRecognizerScope> {
  @override
  void didUpdateWidget(covariant SpanRecognizerScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _disposeReplacedSpanRecognizers(oldWidget.textSpan, widget.textSpan);
  }

  @override
  void dispose() {
    disposeInlineSpanRecognizers(widget.textSpan);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(context, widget.textSpan);
  }
}

enum _ManagedRichTextKind {
  text,
  more,
  ellipsis,
  selection,
}

/// A stateful rich-text wrapper that automatically disposes all
/// [GestureRecognizer]s inside its [InlineSpan] tree when replaced or
/// unmounted.
///
/// Supports standard [Text.rich], [TextMore.rich], [TextEllipsis.rich], and
/// [SelectionText.rich] via named constructors, as well as deferred span
/// construction via [ManagedRichText.builder].
class ManagedRichText extends StatefulWidget {
  const ManagedRichText(
    InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.hyphens,
    this.selectionColor,
  }) : spanBuilder = null,
       primary = null,
       onShowMore = null,
       contextMenuBuilder = null,
       _kind = _ManagedRichTextKind.text;

  const ManagedRichText.builder({
    super.key,
    required InlineSpan Function(BuildContext context) this.spanBuilder,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.hyphens,
    this.selectionColor,
  }) : textSpan = null,
       primary = null,
       onShowMore = null,
       contextMenuBuilder = null,
       _kind = _ManagedRichTextKind.text;

  const ManagedRichText.more(
    InlineSpan this.textSpan, {
    super.key,
    required Color this.primary,
    this.onShowMore,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.hyphens,
    this.selectionColor,
  }) : spanBuilder = null,
       contextMenuBuilder = null,
       _kind = _ManagedRichTextKind.more;

  const ManagedRichText.ellipsis(
    InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.hyphens,
    this.selectionColor,
  }) : spanBuilder = null,
       primary = null,
       onShowMore = null,
       contextMenuBuilder = null,
       _kind = _ManagedRichTextKind.ellipsis;

  const ManagedRichText.selection(
    InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.textAlign,
    this.contextMenuBuilder = openUrlMenuBuilder,
  }) : spanBuilder = null,
       strutStyle = null,
       textDirection = null,
       locale = null,
       softWrap = null,
       overflow = null,
       textScaler = null,
       maxLines = null,
       semanticsLabel = null,
       semanticsIdentifier = null,
       textWidthBasis = null,
       textHeightBehavior = null,
       hyphens = null,
       selectionColor = null,
       primary = null,
       onShowMore = null,
       _kind = _ManagedRichTextKind.selection;

  final InlineSpan? textSpan;
  final InlineSpan Function(BuildContext context)? spanBuilder;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final String? semanticsIdentifier;
  final TextWidthBasis? textWidthBasis;
  final ui.TextHeightBehavior? textHeightBehavior;
  final ui.Hyphens? hyphens;
  final Color? selectionColor;
  final Color? primary;
  final VoidCallback? onShowMore;
  final SelectableRegionContextMenuBuilder? contextMenuBuilder;
  final _ManagedRichTextKind _kind;

  @override
  State<ManagedRichText> createState() => _ManagedRichTextState();
}

class _ManagedRichTextState extends State<ManagedRichText> {
  InlineSpan? _builtSpan;

  @override
  void didUpdateWidget(covariant ManagedRichText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spanBuilder == null) {
      final previousSpan = _builtSpan ?? oldWidget.textSpan;
      _builtSpan = null;
      _disposeReplacedSpanRecognizers(previousSpan, widget.textSpan);
    } else if (oldWidget.spanBuilder == null) {
      _builtSpan = oldWidget.textSpan;
    }
  }

  @override
  void dispose() {
    disposeInlineSpanRecognizers(_builtSpan ?? widget.textSpan);
    _builtSpan = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final InlineSpan span;
    if (widget.spanBuilder case final builder?) {
      final nextSpan = builder(context);
      _disposeReplacedSpanRecognizers(_builtSpan, nextSpan);
      _builtSpan = nextSpan;
      span = nextSpan;
    } else {
      span = widget.textSpan!;
    }

    return switch (widget._kind) {
      _ManagedRichTextKind.text => Text.rich(
        span,
        style: widget.style,
        strutStyle: widget.strutStyle,
        textAlign: widget.textAlign,
        textDirection: widget.textDirection,
        locale: widget.locale,
        softWrap: widget.softWrap,
        overflow: widget.overflow,
        textScaler: widget.textScaler,
        maxLines: widget.maxLines,
        semanticsLabel: widget.semanticsLabel,
        semanticsIdentifier: widget.semanticsIdentifier,
        textWidthBasis: widget.textWidthBasis,
        textHeightBehavior: widget.textHeightBehavior,
        hyphens: widget.hyphens,
        selectionColor: widget.selectionColor,
      ),
      _ManagedRichTextKind.more => TextMore.rich(
        span,
        style: widget.style,
        strutStyle: widget.strutStyle,
        textAlign: widget.textAlign,
        textDirection: widget.textDirection,
        locale: widget.locale,
        softWrap: widget.softWrap,
        overflow: widget.overflow,
        textScaler: widget.textScaler,
        maxLines: widget.maxLines,
        semanticsLabel: widget.semanticsLabel,
        semanticsIdentifier: widget.semanticsIdentifier,
        textWidthBasis: widget.textWidthBasis,
        textHeightBehavior: widget.textHeightBehavior,
        hyphens: widget.hyphens,
        selectionColor: widget.selectionColor,
        primary: widget.primary!,
        onShowMore: widget.onShowMore,
      ),
      _ManagedRichTextKind.ellipsis => TextEllipsis.rich(
        span,
        style: widget.style,
        strutStyle: widget.strutStyle,
        textAlign: widget.textAlign,
        textDirection: widget.textDirection,
        locale: widget.locale,
        softWrap: widget.softWrap,
        overflow: widget.overflow,
        textScaler: widget.textScaler,
        maxLines: widget.maxLines,
        semanticsLabel: widget.semanticsLabel,
        semanticsIdentifier: widget.semanticsIdentifier,
        textWidthBasis: widget.textWidthBasis,
        textHeightBehavior: widget.textHeightBehavior,
        hyphens: widget.hyphens,
        selectionColor: widget.selectionColor,
      ),
      _ManagedRichTextKind.selection => SelectionText.rich(
        span,
        style: widget.style,
        textAlign: widget.textAlign,
        contextMenuBuilder: widget.contextMenuBuilder,
      ),
    };
  }
}
