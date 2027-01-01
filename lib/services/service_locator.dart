import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/services/audio_session.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

VideoPlayerServiceHandler? videoPlayerServiceHandler;
AudioSessionHandler? audioSessionHandler;

Future<void>? _initFuture;

typedef _PendingVideoDetail = ({
  dynamic data,
  int cid,
  String herotag,
  String? artist,
  String? cover,
});

_PendingVideoDetail? _pendingVideoDetail;

bool get _supportsServiceLocator =>
    PlatformUtils.isMobile || Platform.isMacOS || Platform.isLinux;

Future<void> ensureServiceLocator() => setupServiceLocator();

void notifyVideoDetailChange(
  dynamic data,
  int cid,
  String herotag, {
  String? artist,
  String? cover,
}) {
  if (!_supportsServiceLocator || data == null) return;
  final handler = videoPlayerServiceHandler;
  if (handler != null) {
    _pendingVideoDetail = null;
    handler.onVideoDetailChange(
      data,
      cid,
      herotag,
      artist: artist,
      cover: cover,
    );
    return;
  }
  _pendingVideoDetail = (
    data: data,
    cid: cid,
    herotag: herotag,
    artist: artist,
    cover: cover,
  );
  unawaited(setupServiceLocator());
}

void notifyVideoDetailDispose(String herotag) {
  if (_pendingVideoDetail?.herotag == herotag) {
    _pendingVideoDetail = null;
  }
  videoPlayerServiceHandler?.onVideoDetailDispose(herotag);
}

Future<void> setupServiceLocator() {
  if (!_supportsServiceLocator) {
    return Future.value();
  }
  if (audioSessionHandler != null && videoPlayerServiceHandler != null) {
    return Future.value();
  }
  final existing = _initFuture;
  if (existing != null) {
    return existing;
  }
  late final Future<void> future;
  future = _doSetupServiceLocator()
      .catchError((Object e, StackTrace s) {
        if (identical(_initFuture, future)) {
          _initFuture = null;
        }
        _pendingVideoDetail = null;
        if (kDebugMode) {
          debugPrint('initAudioService failed: $e\n$s');
        }
      })
      .whenComplete(() {
        if (identical(_initFuture, future)) {
          _initFuture = null;
        }
      });
  return _initFuture = future;
}

Future<void> _doSetupServiceLocator() async {
  audioSessionHandler ??= AudioSessionHandler();
  final handler = videoPlayerServiceHandler ??= await initAudioService();
  final pending = _pendingVideoDetail;
  if (pending != null) {
    _pendingVideoDetail = null;
    handler.onVideoDetailChange(
      pending.data,
      pending.cid,
      pending.herotag,
      artist: pending.artist,
      cover: pending.cover,
    );
  }
}
