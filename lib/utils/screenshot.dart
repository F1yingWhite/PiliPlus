import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

abstract final class Screenshot {
  static Future<ui.Image> screenshot(
    BuildContext context,
    Widget widget, {
    BoxConstraints constraints = const BoxConstraints(),
    double pixelRatio = 1,
    Future<void> Function()? future,
  }) async {
    final view = View.of(context);

    widget = InheritedTheme.captureAll(
      context,
      MediaQuery(
        data: MediaQuery.maybeOf(context) ?? MediaQueryData.fromView(view),
        child: TickerMode(enabled: false, child: widget),
      ),
    );

    final renderView = RenderView(
      view: view,
      configuration: ViewConfiguration(
        logicalConstraints: constraints,
        devicePixelRatio: pixelRatio,
      ),
    );

    bool isDirty = true;
    final pipelineOwner = PipelineOwner();
    final buildOwner = BuildOwner(
      onBuildScheduled: () => isDirty = true,
      focusManager: FocusManager(),
    );

    pipelineOwner.rootNode = renderView;
    renderView.prepareInitialFrame();

    final rootElement = RenderObjectToWidgetAdapter<RenderBox>(
      container: renderView,
      debugShortDescription: kDebugMode ? 'screenshot' : null,
      child: Directionality(
        textDirection: Directionality.maybeOf(context) ?? .ltr,
        child: widget,
      ),
    ).attachToRenderTree(buildOwner);

    try {
      buildOwner
        ..buildScope(rootElement)
        ..finalizeTree();
      isDirty = false;

      await future?.call().timeout(const Duration(seconds: 10));

      if (isDirty) {
        buildOwner
          ..buildScope(rootElement)
          ..finalizeTree();
      }

      pipelineOwner
        ..flushLayout()
        ..flushCompositingBits()
        ..flushPaint();

      // ignore: invalid_use_of_protected_member
      final layer = renderView.layer;
      if (layer is! OffsetLayer) {
        throw StateError('RenderView layer is not an OffsetLayer: $layer');
      }
      final image = await layer.toImage(
        renderView.paintBounds,
      );

      return image;
    } finally {
      buildOwner
        ..buildScope(rootElement, () {
          rootElement.update(
            RenderObjectToWidgetAdapter<RenderBox>(container: renderView),
          );
        })
        ..finalizeTree();
      buildOwner.focusManager.dispose();
      pipelineOwner
        ..rootNode = null
        ..dispose();
      renderView.dispose();
    }
  }
}
