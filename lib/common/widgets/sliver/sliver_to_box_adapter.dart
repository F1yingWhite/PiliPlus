import 'package:flutter/rendering.dart' show RenderSliverToBoxAdapter;
import 'package:flutter/widgets.dart';

class SliverToBoxWithOffsetAdapter extends SliverToBoxAdapter {
  const SliverToBoxWithOffsetAdapter({
    super.key,
    required this.offset,
    required this.onVisibilityChanged,
    super.child,
  });

  final double offset;
  final ValueChanged<bool> onVisibilityChanged;

  @override
  RenderSliverToBoxWithOffsetAdapter createRenderObject(BuildContext context) =>
      RenderSliverToBoxWithOffsetAdapter(
        offset: offset,
        onVisibilityChanged: onVisibilityChanged,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSliverToBoxWithOffsetAdapter renderObject,
  ) {
    renderObject
      ..offset = offset
      ..onVisibilityChanged = onVisibilityChanged;
  }
}

class RenderSliverToBoxWithOffsetAdapter extends RenderSliverToBoxAdapter {
  RenderSliverToBoxWithOffsetAdapter({
    required this._offset,
    required this.onVisibilityChanged,
    super.child,
  });

  bool? _visible;

  double _offset;
  double get offset => _offset;
  set offset(double value) {
    if (_offset == value) return;
    _offset = value;
    markNeedsLayout();
  }

  ValueChanged<bool> onVisibilityChanged;

  @override
  void performLayout() {
    final visible = constraints.scrollOffset > _offset;
    if (_visible != visible) {
      _visible = visible;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (attached) {
          onVisibilityChanged(visible);
        }
      });
    }
    super.performLayout();
  }
}

class SliverToBoxWithVisibilityAdapter extends SliverToBoxAdapter {
  const SliverToBoxWithVisibilityAdapter({
    super.key,
    required this.onVisibilityChanged,
    super.child,
  });

  final ValueChanged<bool> onVisibilityChanged;

  @override
  RenderSliverToBoxWithVisibilityAdapter createRenderObject(
    BuildContext context,
  ) => RenderSliverToBoxWithVisibilityAdapter(
    onVisibilityChanged: onVisibilityChanged,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSliverToBoxWithVisibilityAdapter renderObject,
  ) {
    renderObject.onVisibilityChanged = onVisibilityChanged;
  }
}

class RenderSliverToBoxWithVisibilityAdapter extends RenderSliverToBoxAdapter {
  RenderSliverToBoxWithVisibilityAdapter({
    required this.onVisibilityChanged,
    super.child,
  });

  ValueChanged<bool> onVisibilityChanged;

  bool? _visible;

  @override
  void performLayout() {
    super.performLayout();
    final visible = geometry!.visible;
    if (_visible != visible) {
      _visible = visible;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (attached) {
          onVisibilityChanged(!visible);
        }
      });
    }
  }
}
