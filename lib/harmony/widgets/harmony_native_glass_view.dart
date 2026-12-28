import 'dart:typed_data' show Uint8List;
import 'dart:ui' show ImageFilter, MaskFilter, BlurStyle, PathFillType;

import 'package:PiliPlus/harmony/harmony_platform.dart';
import 'package:PiliPlus/harmony/theme/harmony_tokens.dart';
import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart' show OneSequenceGestureRecognizer;
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart'
    show PlatformViewController, StandardMessageCodec, SystemChannels;
import 'package:material_ui/material_ui.dart';

/// Paints [shadows] strictly **outside** a rounded-rectangle interior so drop
/// shadows never bleed muddy gray behind a translucent frosted glass capsule.
class HarmonyOuterGlassShadow extends StatelessWidget {
  const HarmonyOuterGlassShadow({
    super.key,
    required this.borderRadius,
    required this.shadows,
    required this.child,
  });

  final double borderRadius;
  final List<BoxShadow> shadows;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (shadows.isEmpty) {
      return child;
    }
    return CustomPaint(
      painter: _OuterRRectShadowPainter(
        borderRadius: borderRadius,
        shadows: shadows,
      ),
      child: child,
    );
  }
}

class _OuterRRectShadowPainter extends CustomPainter {
  const _OuterRRectShadowPainter({
    required this.borderRadius,
    required this.shadows,
  });

  final double borderRadius;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final clampedRadius = borderRadius.clamp(0.0, size.shortestSide / 2.0);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(clampedRadius));

    var maxExtent = 0.0;
    for (final s in shadows) {
      final extent =
          s.blurRadius * 2.5 +
          s.spreadRadius.abs() +
          s.offset.dx.abs() +
          s.offset.dy.abs() +
          8.0;
      if (extent > maxExtent) maxExtent = extent;
    }

    // Even-odd clip cuts out the capsule interior so shadows ONLY appear outside.
    final clipPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(maxExtent))
      ..addRRect(rrect);

    canvas
      ..save()
      ..clipPath(clipPath);
    for (final shadow in shadows) {
      final shadowRect = rrect
          .shift(shadow.offset)
          .inflate(shadow.spreadRadius);
      final paint = Paint()
        ..color = shadow.color
        ..maskFilter = shadow.blurRadius > 0
            ? MaskFilter.blur(BlurStyle.normal, shadow.blurSigma)
            : null;
      canvas.drawRRect(shadowRect, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OuterRRectShadowPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.shadows != shadows;
  }
}

/// Luminous specular glass rim painter: crisp bright top light-catching rim
/// tapering into a subtle frosted side/bottom edge.
class _SpecularGlassRimPainter extends CustomPainter {
  const _SpecularGlassRimPainter({
    required this.borderRadius,
    required this.isDark,
    required this.strokeWidth,
  });

  final double borderRadius;
  final bool isDark;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final clampedRadius = borderRadius.clamp(0.0, size.shortestSide / 2.0);
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2.0),
      Radius.circular(
        (clampedRadius - strokeWidth / 2.0).clamp(0.0, clampedRadius),
      ),
    );

    // Subtle outer hairline contrast ring so luminous white rim stays crisp on
    // bright light canvases (`#F2F4F7`) as well as colorful blurred covers.
    final outerHairline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..color = isDark ? const Color(0x38000000) : const Color(0x170F172A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(0.25),
        Radius.circular((clampedRadius - 0.25).clamp(0.0, clampedRadius)),
      ),
      outerHairline,
    );

    final rimGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: isDark
          ? const <Color>[
              Color(0x66FFFFFF),
              Color(0x28FFFFFF),
              Color(0x14FFFFFF),
              Color(0x36FFFFFF),
            ]
          : const <Color>[
              Color(0xF5FFFFFF),
              Color(0xA6FFFFFF),
              Color(0x52FFFFFF),
              Color(0xCCFFFFFF),
            ],
      stops: const <double>[0.0, 0.28, 0.72, 1.0],
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = rimGradient.createShader(rect);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _SpecularGlassRimPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.isDark != isDark ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// Fixed multi-layer Flutter frosted liquid-glass surface (separate base frosted
/// tint, top specular light sheen, bottom caustic bounce, and luminous rim —
/// never clobbering `color` with `gradient` inside one `BoxDecoration`).
class HarmonyFlutterGlassBackdrop extends StatelessWidget {
  const HarmonyFlutterGlassBackdrop({
    super.key,
    required this.borderRadius,
    required this.isDark,
    required this.clearSurface,
    this.isDock = false,
    this.child,
  });

  final double borderRadius;
  final bool isDark;
  final bool clearSurface;
  final bool isDock;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final shapeRadius = BorderRadius.circular(borderRadius);
    final sigma = isDock
        ? 24.0
        : (clearSurface ? 22.0 : HarmonySurfaceTokens.glassCapsuleBlurSigma);

    // Translucent luminous frosted base tint — lets blurred video cover colors
    // glow through ("光感") without looking milky/opaque or muddy.
    final baseTint = isDock
        ? (isDark ? const Color(0x88161922) : const Color(0x85FFFFFF))
        : (clearSurface
              ? (isDark ? const Color(0x74181D29) : const Color(0x78FFFFFF))
              : (isDark ? const Color(0x8A161A24) : const Color(0x9CFFFFFF)));

    // Dual-edge optical specular sheen: crisp bright top light-catch + subtle
    // bottom internal caustic reflection matching HDS FrostedGlass refraction.
    final sheenColors = isDark
        ? <Color>[
            isDock ? const Color(0x30FFFFFF) : const Color(0x38FFFFFF),
            const Color(0x0EFFFFFF),
            const Color(0x00FFFFFF),
            const Color(0x18FFFFFF),
          ]
        : const <Color>[
            Color(0x94FFFFFF),
            Color(0x2EFFFFFF),
            Color(0x00FFFFFF),
            Color(0x45FFFFFF),
          ];

    return ClipRRect(
      borderRadius: shapeRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: ColoredBox(
          color: baseTint,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: sheenColors,
                stops: const <double>[0.0, 0.34, 0.70, 1.0],
              ),
            ),
            child: CustomPaint(
              foregroundPainter: _SpecularGlassRimPainter(
                borderRadius: borderRadius,
                isDark: isDark,
                strokeWidth: clearSurface || isDock ? 1.15 : 0.9,
              ),
              child: child ?? const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Native HarmonyOS 7 `HdsTabs` (`hdsMaterial.MaterialType.IMMERSIVE`) HCPP
/// `PlatformView` backdrop (`BiliGlassPlatformViewPlugin.ets`).
///
/// Uses only cross-platform Flutter `PlatformViewLink` / `PlatformViewSurface`
/// + `SystemChannels.platform_views` so this file compiles cleanly on Android,
/// iOS, Desktop, Web, and HarmonyOS 3.50 without OHOS-only Dart symbols.
class HarmonyNativeHdsGlassBackdrop extends StatelessWidget {
  const HarmonyNativeHdsGlassBackdrop({
    super.key,
    required this.height,
    this.width,
    required this.isDark,
    required this.clearSurface,
    this.isDock = false,
  });

  static const String viewType = 'com.piliplus.harmony/glass_capsule';

  final double height;
  final double? width;
  final bool isDark;
  final bool clearSurface;
  final bool isDock;

  static bool get isSupported =>
      HarmonyPlatform.isNativeOhos && HarmonyPlatform.useNativeHdsGlass.value;

  @override
  Widget build(BuildContext context) {
    final layoutDirection =
        Directionality.maybeOf(context) ?? TextDirection.ltr;
    final creationParams = <String, Object>{
      'height': height,
      'width': width ?? height,
      'isDark': isDark,
      'clearSurface': clearSurface,
      'isDock': isDock,
    };

    return IgnorePointer(
      child: PlatformViewLink(
        key: ValueKey<String>('hds_glass_${isDark}_${clearSurface}_$isDock'),
        viewType: viewType,
        surfaceFactory:
            (BuildContext context, PlatformViewController controller) {
              return PlatformViewSurface(
                controller: controller,
                gestureRecognizers:
                    const <Factory<OneSequenceGestureRecognizer>>{},
                hitTestBehavior: PlatformViewHitTestBehavior.transparent,
              );
            },
        onCreatePlatformView: (PlatformViewCreationParams params) {
          return _OhosHybridGlassViewController(
              viewId: params.id,
              viewType: viewType,
              layoutDirection: layoutDirection,
              creationParams: creationParams,
            )
            ..addOnPlatformViewCreatedListener(
              params.onPlatformViewCreated,
            )
            ..create();
        },
      ),
    );
  }
}

/// Cross-platform-safe HCPP `PlatformViewController` speaking the exact
/// `ExpensiveOhosViewController` (`hybrid: true`) protocol expected by
/// `@ohos/flutter_ohos`'s `PlatformViewsControllerHybrid`.
class _OhosHybridGlassViewController extends PlatformViewController {
  _OhosHybridGlassViewController({
    required this.viewId,
    required this.viewType,
    required this.layoutDirection,
    required this.creationParams,
  });

  @override
  final int viewId;
  final String viewType;
  final TextDirection layoutDirection;
  final Map<String, Object> creationParams;

  final List<void Function(int)> _createdListeners = <void Function(int)>[];
  bool _creatingOrCreated = false;
  bool _disposed = false;

  @override
  bool get awaitingCreation => !_creatingOrCreated;

  void addOnPlatformViewCreatedListener(void Function(int) listener) {
    _createdListeners.add(listener);
  }

  @override
  Future<void> create({Size? size, Offset? position}) async {
    if (_disposed || _creatingOrCreated) return;
    _creatingOrCreated = true;
    final encoded = const StandardMessageCodec().encodeMessage(creationParams);
    final args = <String, Object?>{
      'id': viewId,
      'viewType': viewType,
      'direction': layoutDirection == TextDirection.rtl ? 1 : 0,
      'hybrid': true,
      if (size != null) 'width': size.width,
      if (size != null) 'height': size.height,
      if (position != null) 'left': position.dx,
      if (position != null) 'top': position.dy,
      if (encoded != null)
        'params': Uint8List.view(
          encoded.buffer,
          encoded.offsetInBytes,
          encoded.lengthInBytes,
        ),
    };
    try {
      await SystemChannels.platform_views.invokeMethod<dynamic>('create', args);
      if (!_disposed) {
        for (final listener in _createdListeners) {
          listener(viewId);
        }
      }
    } catch (_) {
      // Ignore if host platform does not support OHOS HCPP views.
    }
  }

  @override
  Future<void> clearFocus() async {}

  @override
  Future<void> dispatchPointerEvent(PointerEvent event) async {}

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _createdListeners.clear();
    try {
      await SystemChannels.platform_views_2.invokeMethod<void>(
        'dispose',
        <String, Object>{'id': viewId, 'hybrid': true},
      );
    } catch (_) {}
  }
}
