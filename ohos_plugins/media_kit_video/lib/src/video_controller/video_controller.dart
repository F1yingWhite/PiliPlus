import 'dart:async' show unawaited;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:media_kit/media_kit.dart';

import 'package:media_kit_video/src/video_controller/video_controller_configuration.dart';

/// Bridges a HarmonyOS [Player] (`BiliPlayerPlugin.ets` surface texture) to
/// Flutter's `Texture(textureId: ...)` widget and `SimpleVideo` / `Video`.
class VideoController {
  /// Underlying `media_kit` player instance.
  final Player player;

  /// Video output configuration.
  final VideoControllerConfiguration configuration;

  /// Flutter `TextureRegistry` texture ID produced by `BiliPlayerPlugin.create`.
  ValueNotifier<int?> get id => player.textureIdNotifier;

  /// Decoded video dimensions (`Rect.fromLTWH(0, 0, width, height)`).
  ValueNotifier<ui.Rect?> get rect => player.videoRectNotifier;

  /// Completes once the native surface renders its first video frame.
  Future<void> get waitUntilFirstFrameRendered => player.firstFrameFuture;

  VideoController._(this.player, {required this.configuration});

  static Future<void> _applyConfiguration(
    Player player,
    VideoControllerConfiguration configuration,
  ) async {
    await player.ensureSessionReady();
    if (!configuration.enableHardwareAcceleration) {
      await player.setProperty('hwdec', 'no');
    } else if (configuration.hwdec != null && configuration.hwdec!.isNotEmpty) {
      await player.setProperty('hwdec', configuration.hwdec!);
    }
    if (configuration.width != null &&
        configuration.height != null &&
        configuration.width! > 0 &&
        configuration.height! > 0) {
      await player.resize(configuration.width!, configuration.height!);
    }
  }

  /// Creates and awaits readiness of a [VideoController] for [player].
  static Future<VideoController> create(
    Player player, {
    VideoControllerConfiguration configuration =
        const VideoControllerConfiguration(),
  }) async {
    await _applyConfiguration(player, configuration);
    return VideoController._(player, configuration: configuration);
  }

  /// Synchronous factory for callers that do not await [VideoController.create].
  factory VideoController(
    Player player, {
    VideoControllerConfiguration configuration =
        const VideoControllerConfiguration(),
  }) {
    final controller = VideoController._(player, configuration: configuration);
    unawaited(
      _applyConfiguration(player, configuration).catchError((Object _) {}),
    );
    return controller;
  }

  /// Requests a resize of the native Flutter surface buffer.
  Future<void> setSize({int? width, int? height}) async {
    if (width != null && height != null && width > 0 && height > 0) {
      await player.resize(width, height);
    }
  }
}
