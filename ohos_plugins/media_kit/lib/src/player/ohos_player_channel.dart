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

  static const int _maxEventRetryAttempts = 3;
  static const int _initialEventRetryDelayMs = 250;

  static StreamController<Map<String, Object?>>? _eventsController;
  static StreamSubscription<dynamic>? _nativeEventsSub;
  static Timer? _eventsRetryTimer;
  static int _eventsRetryAttempts = 0;

  static void _scheduleNativeEventsRetry() {
    if (_eventsRetryTimer != null) return;
    final controller = _eventsController;
    if (controller == null || !controller.hasListener) return;
    if (_eventsRetryAttempts >= _maxEventRetryAttempts) return;
    final delayMs = _initialEventRetryDelayMs << _eventsRetryAttempts;
    _eventsRetryAttempts++;
    _eventsRetryTimer = Timer(Duration(milliseconds: delayMs), () {
      _eventsRetryTimer = null;
      final currentController = _eventsController;
      if (currentController == null || !currentController.hasListener) return;
      _ensureNativeEventsSubscription();
    });
  }

  static void _ensureNativeEventsSubscription() {
    if (_nativeEventsSub != null) return;
    _eventsRetryTimer?.cancel();
    _eventsRetryTimer = null;
    try {
      _nativeEventsSub = _events.receiveBroadcastStream().listen(
        (dynamic event) {
          _eventsRetryAttempts = 0;
          final controller = _eventsController;
          if (controller == null || !controller.hasListener) return;
          if (event is Map<String, Object?>) {
            controller.add(event);
          } else if (event is Map) {
            controller.add(
              event.map<String, Object?>(
                (Object? k, Object? v) =>
                    MapEntry<String, Object?>(k.toString(), v),
              ),
            );
          } else {
            controller.add(const <String, Object?>{});
          }
        },
        onError: (Object error) {
          // Swallow transient EventChannel / MissingPluginException errors.
          _nativeEventsSub = null;
          if (error is! MissingPluginException) {
            _scheduleNativeEventsRetry();
          }
        },
        onDone: () {
          _nativeEventsSub = null;
          _scheduleNativeEventsRetry();
        },
        cancelOnError: true,
      );
    } catch (error) {
      _nativeEventsSub = null;
      if (error is! MissingPluginException) {
        _scheduleNativeEventsRetry();
      }
    }
  }

  static void _stopNativeEventsSubscription() {
    _eventsRetryTimer?.cancel();
    _eventsRetryTimer = null;
    _eventsRetryAttempts = 0;
    final cancelFuture = _nativeEventsSub?.cancel();
    _nativeEventsSub = null;
    if (cancelFuture != null) {
      unawaited(cancelFuture.catchError((Object _) {}));
    }
  }

  /// Shared broadcast stream of native player state & discrete event payloads.
  static Stream<Map<String, Object?>> get events {
    final controller = _eventsController ??=
        StreamController<Map<String, Object?>>.broadcast(
          onListen: _ensureNativeEventsSubscription,
          onCancel: _stopNativeEventsSubscription,
        );
    if (controller.hasListener &&
        _nativeEventsSub == null &&
        _eventsRetryTimer == null &&
        _eventsRetryAttempts < _maxEventRetryAttempts) {
      _ensureNativeEventsSubscription();
    }
    return controller.stream;
  }

  static Future<OhosPlayerSessionHandle?> create({
    bool diagnostics = false,
  }) async {
    final rawFuture = _method.invokeMapMethod<Object?, Object?>(
      'create',
      <String, Object?>{'diagnostics': diagnostics},
    );
    var timedOut = false;
    unawaited(
      rawFuture.then(
        (Map<Object?, Object?>? lateResult) {
          if (timedOut && lateResult != null) {
            final sid = (lateResult['sessionId'] as num?)?.toInt() ?? 0;
            if (sid > 0) {
              unawaited(release(sid));
            }
          }
        },
        onError: (Object _) {},
      ),
    );
    try {
      final raw = await rawFuture.timeout(const Duration(seconds: 5));
      if (raw == null) return null;
      final sid = (raw['sessionId'] as num?)?.toInt() ?? 0;
      final tid = (raw['textureId'] as num?)?.toInt() ?? -1;
      if (sid <= 0 || tid < 0) {
        if (sid > 0) {
          unawaited(release(sid));
        }
        return null;
      }
      if (_eventsController?.hasListener == true &&
          _nativeEventsSub == null &&
          _eventsRetryTimer == null) {
        _eventsRetryAttempts = 0;
        _ensureNativeEventsSubscription();
      }
      return OhosPlayerSessionHandle(sessionId: sid, textureId: tid);
    } on TimeoutException {
      timedOut = true;
      return null;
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
    bool? audioOnly,
    String? lavfiComplex,
    int? videoRotation,
    int? hintWidth,
    int? hintHeight,
    String? cacheProfile,
    bool? exactStart,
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
      'audioOnly': ?audioOnly,
      'lavfiComplex': ?lavfiComplex,
      'videoRotation': ?videoRotation,
      'hintWidth': ?hintWidth,
      'hintHeight': ?hintHeight,
      'cacheProfile': ?cacheProfile,
      'exactStart': ?exactStart,
    });
  }

  static Future<void> play(int sessionId) =>
      _safeCall('play', <String, Object?>{'sessionId': sessionId});

  static Future<void> pause(int sessionId) =>
      _safeCall('pause', <String, Object?>{'sessionId': sessionId});

  static Future<void> stop(int sessionId) =>
      _safeCall('stop', <String, Object?>{'sessionId': sessionId});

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
      return await _method
          .invokeMethod<Uint8List>(
            'captureFrame',
            <String, Object?>{'sessionId': sessionId},
          )
          .timeout(const Duration(seconds: 5));
    } on TimeoutException {
      return null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<bool> preloadMedia({
    required String videoUrl,
    String? audioUrl,
    List<String>? videoBackups,
    List<String>? audioBackups,
    Map<String, String>? headers,
    String? proxy,
    double startSeconds = 0.0,
    String? cacheProfile,
    bool? exactStart,
    String? hwdec,
  }) async {
    try {
      final result = await _method.invokeMethod<bool>(
        'preloadMedia',
        <String, Object?>{
          'videoUrl': videoUrl,
          'audioUrl': ?audioUrl,
          'videoBackups': ?videoBackups,
          'audioBackups': ?audioBackups,
          'headers': ?headers,
          'proxy': ?proxy,
          'startSeconds': startSeconds,
          'cacheProfile': ?cacheProfile,
          'exactStart': ?exactStart,
          'hwdec': ?hwdec,
        },
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> cancelPreload() async {
    try {
      await _method.invokeMethod<void>('cancelPreload');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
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
