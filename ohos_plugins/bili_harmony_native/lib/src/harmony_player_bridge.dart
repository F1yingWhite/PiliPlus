import 'dart:async';

import 'package:flutter/services.dart';

/// Handle returned when creating a native `bilimpv` / AVPlayer texture session.
class HarmonyPlayerSessionHandle {
  const HarmonyPlayerSessionHandle({
    required this.sessionId,
    required this.textureId,
  });

  final int sessionId;
  final int textureId;
}

/// Hardware/software codec capability probe from `player_codec_capability.cpp`.
class HarmonyCodecCapabilities {
  const HarmonyCodecCapabilities({
    required this.ready,
    required this.avc,
    required this.hevc,
    required this.av1,
    required this.avcHardware,
    required this.hevcHardware,
    required this.av1Hardware,
  });

  final bool ready;
  final bool avc;
  final bool hevc;
  final bool av1;
  final bool avcHardware;
  final bool hevcHardware;
  final bool av1Hardware;

  factory HarmonyCodecCapabilities.fromMap(Map<Object?, Object?> map) {
    return HarmonyCodecCapabilities(
      ready: map['ready'] == true,
      avc: map['avc'] == true,
      hevc: map['hevc'] == true,
      av1: map['av1'] == true,
      avcHardware: map['avcHardware'] == true,
      hevcHardware: map['hevcHardware'] == true,
      av1Hardware: map['av1Hardware'] == true,
    );
  }
}

class _CachedEventStream {
  _CachedEventStream(this._channel);

  final EventChannel _channel;
  StreamController<Map<String, Object?>>? _controller;
  Stream<Map<String, Object?>>? _cached;

  Stream<Map<String, Object?>> get stream {
    final existing = _cached;
    if (existing != null && !(_controller?.isClosed ?? true)) {
      return existing;
    }

    StreamSubscription<dynamic>? upstream;
    late final StreamController<Map<String, Object?>> controller;

    void clearAndCleanup() {
      if (identical(_controller, controller)) {
        _controller = null;
        _cached = null;
      }
      final cancelFuture = upstream?.cancel();
      upstream = null;
      if (cancelFuture != null) {
        unawaited(cancelFuture.catchError((Object _) {}));
      }
    }

    controller = StreamController<Map<String, Object?>>.broadcast(
      onListen: () {
        if (upstream != null || controller.isClosed) return;
        try {
          upstream = _channel.receiveBroadcastStream().listen(
            (dynamic event) {
              if (controller.isClosed) return;
              if (event is Map) {
                controller.add(
                  event.map(
                    (dynamic k, dynamic v) =>
                        MapEntry<String, Object?>(k.toString(), v),
                  ),
                );
              } else {
                controller.add(const <String, Object?>{});
              }
            },
            onError: (Object _) {
              clearAndCleanup();
              if (!controller.isClosed) {
                unawaited(controller.close());
              }
            },
            onDone: () {
              clearAndCleanup();
              if (!controller.isClosed) {
                unawaited(controller.close());
              }
            },
            cancelOnError: true,
          );
        } catch (_) {
          clearAndCleanup();
          if (!controller.isClosed) {
            unawaited(controller.close());
          }
        }
      },
      onCancel: () {
        clearAndCleanup();
        if (!controller.isClosed) {
          unawaited(controller.close());
        }
      },
    );

    final cachedStream = controller.stream;
    _controller = controller;
    _cached = cachedStream;
    return cachedStream;
  }
}

/// Native `libbilimpv.so` (+ AVPlayer fallback) texture playback channel client.
class HarmonyPlayerBridge {
  HarmonyPlayerBridge._();

  static const MethodChannel _method = MethodChannel('com.piliplus.harmony/player');
  static final _CachedEventStream _eventStream = _CachedEventStream(
    const EventChannel('com.piliplus.harmony/player/events'),
  );

  static Stream<Map<String, Object?>> get events => _eventStream.stream;

  static Future<HarmonyCodecCapabilities?> codecCapabilities({
    int width = 1920,
    int height = 1080,
    int frameRate = 60,
  }) async {
    try {
      final raw = await _method
          .invokeMapMethod<Object?, Object?>(
            'codecCapabilities',
            <String, Object?>{
              'width': width,
              'height': height,
              'frameRate': frameRate,
            },
          )
          .timeout(const Duration(seconds: 5));
      if (raw == null) return null;
      return HarmonyCodecCapabilities.fromMap(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  static Future<HarmonyPlayerSessionHandle?> create({
    bool diagnostics = false,
  }) async {
    try {
      final raw = await _method
          .invokeMapMethod<Object?, Object?>(
            'create',
            <String, Object?>{'diagnostics': diagnostics},
          )
          .timeout(const Duration(seconds: 5));
      if (raw == null) return null;
      final sid = (raw['sessionId'] as num?)?.toInt() ?? 0;
      final tid = (raw['textureId'] as num?)?.toInt() ?? -1;
      if (sid <= 0 || tid < 0) return null;
      return HarmonyPlayerSessionHandle(sessionId: sid, textureId: tid);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  static Future<void> open({
    required int sessionId,
    required String videoUrl,
    String audioUrl = '',
    List<String> videoBackups = const <String>[],
    List<String> audioBackups = const <String>[],
    Map<String, String> headers = const <String, String>{},
    String proxy = '',
    double startSeconds = 0,
    int? sourceVersion,
    bool autoPlay = true,
  }) async {
    try {
      await _method.invokeMethod<void>('open', <String, Object?>{
        'sessionId': sessionId,
        'videoUrl': videoUrl,
        'audioUrl': audioUrl,
        'videoBackups': videoBackups,
        'audioBackups': audioBackups,
        'headers': headers,
        'proxy': proxy,
        'startSeconds': startSeconds,
        'sourceVersion': ?sourceVersion,
        'autoPlay': autoPlay,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<void> reload({
    required int sessionId,
    required String videoUrl,
    String audioUrl = '',
    List<String> videoBackups = const <String>[],
    List<String> audioBackups = const <String>[],
    Map<String, String> headers = const <String, String>{},
    String proxy = '',
    double seconds = 0,
    int? sourceVersion,
  }) async {
    try {
      await _method.invokeMethod<void>('reload', <String, Object?>{
        'sessionId': sessionId,
        'videoUrl': videoUrl,
        'audioUrl': audioUrl,
        'videoBackups': videoBackups,
        'audioBackups': audioBackups,
        'headers': headers,
        'proxy': proxy,
        'seconds': seconds,
        'sourceVersion': ?sourceVersion,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<void> play(int sessionId) => _safeCall('play', <String, Object?>{'sessionId': sessionId});

  static Future<void> pause(int sessionId) => _safeCall('pause', <String, Object?>{'sessionId': sessionId});

  static Future<void> seek(
    int sessionId,
    double seconds, {
    int requestId = 0,
    bool precise = true,
  }) =>
      _safeCall('seek', <String, Object?>{
        'sessionId': sessionId,
        'seconds': seconds,
        'requestId': requestId,
        'precise': precise,
      });

  static Future<void> setRate(int sessionId, double rate) => _safeCall('setRate', <String, Object?>{
        'sessionId': sessionId,
        'rate': rate,
      });

  static Future<void> setVolume(int sessionId, double volume) => _safeCall('setVolume', <String, Object?>{
        'sessionId': sessionId,
        'volume': volume,
      });

  static Future<void> setAudioOnly(int sessionId, bool enabled) => _safeCall('setAudioOnly', <String, Object?>{
        'sessionId': sessionId,
        'enabled': enabled,
      });

  static Future<void> resize(int sessionId, int width, int height) => _safeCall('resize', <String, Object?>{
        'sessionId': sessionId,
        'width': width,
        'height': height,
      });

  static Future<Uint8List?> captureFrame(int sessionId) async {
    try {
      return await _method
          .invokeMethod<Uint8List>('captureFrame', <String, Object?>{
            'sessionId': sessionId,
          })
          .timeout(const Duration(seconds: 5));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  static Future<void> release(int sessionId) => _safeCall('release', <String, Object?>{'sessionId': sessionId});

  static Future<void> _safeCall(String method, Map<String, Object?> args) async {
    try {
      await _method.invokeMethod<void>(method, args);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}

/// HarmonyOS `@kit.AVSessionKit` + `@kit.BackgroundTasksKit` media control bridge.
class HarmonyAvSessionBridge {
  HarmonyAvSessionBridge._();

  static const MethodChannel _method = MethodChannel('com.piliplus.harmony/avsession');
  static final _CachedEventStream _commandStream = _CachedEventStream(
    const EventChannel('com.piliplus.harmony/avsession/events'),
  );

  static Stream<Map<String, Object?>> get commands => _commandStream.stream;

  static Future<bool> updateSession({
    required String assetId,
    required String title,
    String artist = '',
    String mediaImage = '',
    int durationMs = 0,
    int positionMs = 0,
    double speed = 1.0,
    required bool playing,
    bool buffering = false,
    bool keepBackground = false,
    bool isLive = false,
    bool completed = false,
    bool canSkipNext = false,
    bool canSkipPrev = false,
  }) async {
    try {
      final ok = await _method.invokeMethod<bool>('updateSession', <String, Object?>{
        'assetId': assetId,
        'title': title,
        'artist': artist,
        'mediaImage': mediaImage,
        'durationMs': durationMs,
        'positionMs': positionMs,
        'speed': speed,
        'playing': playing,
        'buffering': buffering,
        'keepBackground': keepBackground,
        'isLive': isLive,
        'completed': completed,
        'canSkipNext': canSkipNext,
        'canSkipPrev': canSkipPrev,
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> setBackgroundAudio(bool enabled) async {
    try {
      final ok = await _method.invokeMethod<bool>('setBackgroundAudio', <String, Object?>{
        'enabled': enabled,
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> release() async {
    try {
      await _method.invokeMethod<void>('release');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}

/// HarmonyOS `@kit.ArkUI` Picture-in-Picture bridge.
class HarmonyPipBridge {
  HarmonyPipBridge._();

  static const MethodChannel _method = MethodChannel('com.piliplus.harmony/pip');
  static final _CachedEventStream _eventStream = _CachedEventStream(
    const EventChannel('com.piliplus.harmony/pip/events'),
  );

  static Stream<Map<String, Object?>> get events => _eventStream.stream;

  static Future<bool> isSupported() async {
    try {
      return (await _method.invokeMethod<bool>('isSupported')) == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> enterPip({
    int? width,
    int? height,
    bool autoEnter = false,
    bool isLive = false,
    bool isPlaying = false,
  }) async {
    try {
      return (await _method.invokeMethod<bool>('enterPip', <String, Object?>{
            'width': ?width,
            'height': ?height,
            'autoEnter': autoEnter,
            'isLive': isLive,
            'isPlaying': isPlaying,
          })) ==
          true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> updatePipState({
    required bool isPlaying,
    bool isLive = false,
  }) async {
    try {
      await _method.invokeMethod<void>('updatePipState', <String, Object?>{
        'isPlaying': isPlaying,
        'isLive': isLive,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<void> stopPip() async {
    try {
      await _method.invokeMethod<void>('stopPip');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}

/// Native `libbiliavmux.so` DASH video+audio MP4 muxer bridge.
class HarmonyAvMuxBridge {
  HarmonyAvMuxBridge._();

  static const MethodChannel _method = MethodChannel('com.piliplus.harmony/avmux');
  static final _CachedEventStream _eventStream = _CachedEventStream(
    const EventChannel('com.piliplus.harmony/avmux/events'),
  );

  static Stream<Map<String, Object?>> get events => _eventStream.stream;

  static Future<Map<String, Object?>?> startMux({
    required String jobId,
    required String videoPath,
    required String audioPath,
    required String outputPath,
  }) async {
    try {
      return await _method.invokeMapMethod<String, Object?>('startMux', <String, Object?>{
        'jobId': jobId,
        'videoPath': videoPath,
        'audioPath': audioPath,
        'outputPath': outputPath,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> cancelMux(String jobId) async {
    try {
      await _method.invokeMethod<void>('cancelMux', <String, Object?>{'jobId': jobId});
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<Map<String, Object?>?> validateMp4(String path) async {
    try {
      return await _method.invokeMapMethod<String, Object?>('validateMp4', <String, Object?>{
        'path': path,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
