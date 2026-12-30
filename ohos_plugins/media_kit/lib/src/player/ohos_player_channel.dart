import 'dart:async';

import 'package:flutter/services.dart';

/// Handle returned by `BiliPlayerPlugin.ets` when creating a native session.
class OhosPlayerSessionHandle {
  final int sessionId;
  final int textureId;

  const OhosPlayerSessionHandle({
    required this.sessionId,
    required this.textureId,
  });
}

/// Shared MethodChannel / EventChannel client for `BiliPlayerPlugin.ets`
/// (`com.piliplus.harmony/player` & `com.piliplus.harmony/player/events`).
abstract final class OhosPlayerChannel {
  static const MethodChannel _method = MethodChannel(
    'com.piliplus.harmony/player',
  );
  static const EventChannel _events = EventChannel(
    'com.piliplus.harmony/player/events',
  );

  static Stream<Map<String, Object?>>? _broadcastEvents;

  /// Shared broadcast stream of native player state & discrete event payloads.
  static Stream<Map<String, Object?>> get events {
    return _broadcastEvents ??= _events
        .receiveBroadcastStream()
        .map<Map<String, Object?>>((dynamic event) {
          if (event is Map) {
            return event.map(
              (dynamic k, dynamic v) =>
                  MapEntry<String, Object?>(k.toString(), v),
            );
          }
          return const <String, Object?>{};
        })
        .handleError((Object _) {})
        .asBroadcastStream();
  }

  static Future<OhosPlayerSessionHandle?> create({
    bool diagnostics = true,
  }) async {
    try {
      final raw = await _method.invokeMapMethod<Object?, Object?>(
        'create',
        <String, Object?>{'diagnostics': diagnostics},
      );
      if (raw == null) return null;
      final sid = (raw['sessionId'] as num?)?.toInt() ?? 0;
      final tid = (raw['textureId'] as num?)?.toInt() ?? -1;
      if (sid <= 0 || tid < 0) return null;
      return OhosPlayerSessionHandle(sessionId: sid, textureId: tid);
    } on MissingPluginException {
      return null;
    } on PlatformException {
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
    double startSeconds = 0.0,
    required int sourceVersion,
    required bool autoPlay,
  }) async {
    await _safeCall('open', <String, Object?>{
      'sessionId': sessionId,
      'videoUrl': videoUrl,
      'audioUrl': audioUrl,
      'videoBackups': videoBackups,
      'audioBackups': audioBackups,
      'headers': headers,
      'proxy': proxy,
      'startSeconds': startSeconds,
      'sourceVersion': sourceVersion,
      'autoPlay': autoPlay,
    });
  }

  static Future<void> play(int sessionId) =>
      _safeCall('play', <String, Object?>{'sessionId': sessionId});

  static Future<void> pause(int sessionId) =>
      _safeCall('pause', <String, Object?>{'sessionId': sessionId});

  static Future<void> seek(
    int sessionId,
    double seconds, {
    int requestId = 0,
    bool precise = true,
  }) => _safeCall('seek', <String, Object?>{
    'sessionId': sessionId,
    'seconds': seconds,
    'requestId': requestId,
    'precise': precise,
  });

  static Future<void> setRate(int sessionId, double rate) => _safeCall(
    'setRate',
    <String, Object?>{'sessionId': sessionId, 'rate': rate},
  );

  static Future<void> setVolume(int sessionId, double volume) => _safeCall(
    'setVolume',
    <String, Object?>{'sessionId': sessionId, 'volume': volume},
  );

  static Future<void> setAudioOnly(int sessionId, bool enabled) => _safeCall(
    'setAudioOnly',
    <String, Object?>{'sessionId': sessionId, 'enabled': enabled},
  );

  static Future<void> setVideoRotation(int sessionId, int degrees) => _safeCall(
    'setVideoRotation',
    <String, Object?>{'sessionId': sessionId, 'degrees': degrees},
  );

  static Future<void> setProperty(int sessionId, String name, String value) =>
      _safeCall('setProperty', <String, Object?>{
        'sessionId': sessionId,
        'name': name,
        'value': value,
      });

  static Future<void> resize(int sessionId, int width, int height) => _safeCall(
    'resize',
    <String, Object?>{'sessionId': sessionId, 'width': width, 'height': height},
  );

  static Future<Uint8List?> captureFrame(int sessionId) async {
    try {
      return await _method.invokeMethod<Uint8List>(
        'captureFrame',
        <String, Object?>{'sessionId': sessionId},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> release(int sessionId) =>
      _safeCall('release', <String, Object?>{'sessionId': sessionId});

  static Future<void> _safeCall(
    String method,
    Map<String, Object?> args,
  ) async {
    try {
      await _method.invokeMethod<void>(method, args);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}
