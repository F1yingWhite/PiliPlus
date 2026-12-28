import 'dart:ui' as ui;

import 'package:nativeapi/nativeapi.dart' as nativeapi;

export 'package:nativeapi/nativeapi.dart'
    show Display, DisplayEvent, DisplayManager;

extension NativePointToOffset on nativeapi.Point {
  ui.Offset toOffset() => ui.Offset(x, y);
}

extension NativeSizeToSize on nativeapi.Size {
  ui.Size toSize() => ui.Size(width, height);
}

extension NativeRectToRect on nativeapi.Rectangle {
  ui.Rect toRect() => ui.Rect.fromLTWH(x, y, width, height);
}
