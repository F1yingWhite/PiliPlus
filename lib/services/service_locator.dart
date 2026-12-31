import 'dart:io' show Platform;

import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/services/audio_session.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

VideoPlayerServiceHandler? videoPlayerServiceHandler;
AudioSessionHandler? audioSessionHandler;

Future<void>? _initFuture;

Future<void> setupServiceLocator() {
  if (!(PlatformUtils.isMobile || Platform.isMacOS || Platform.isLinux)) {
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
  videoPlayerServiceHandler ??= await initAudioService();
}
