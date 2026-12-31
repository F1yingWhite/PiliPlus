import 'dart:async' show StreamSubscription, unawaited;

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';

class AudioSessionHandler {
  AudioSession? _session;
  late final Future<AudioSession?> _initFuture;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _becomingNoisySub;
  bool _shouldResume = false;
  bool _ducked = false;
  bool _duckedOhos = false;
  double? _preDuckVolume;

  Future<bool> setActive(bool active) async {
    try {
      final session = _session ?? await _initFuture;
      if (session == null) return false;
      return await session.setActive(active);
    } catch (_) {
      return false;
    }
  }

  AudioSessionHandler() {
    _initFuture = initSession();
  }

  Future<AudioSession?> initSession() async {
    try {
      final session = await AudioSession.instance;
      _session = session;
      await session.configure(const AudioSessionConfiguration.music());

      await _interruptionSub?.cancel();
      _interruptionSub = session.interruptionEventStream.listen(_onInterrupted);

      // 耳机拔出暂停
      await _becomingNoisySub?.cancel();
      _becomingNoisySub = session.becomingNoisyEventStream.listen((_) {
        videoPlayerServiceHandler?.onPause?.call() ??
            PlPlayerController.pauseIfExists();
      });
      return session;
    } catch (_) {
      return null;
    }
  }

  Future<void> dispose() async {
    await _interruptionSub?.cancel();
    _interruptionSub = null;
    await _becomingNoisySub?.cancel();
    _becomingNoisySub = null;
  }

  Future<void> _restoreMobileSystemVolume(double volume) async {
    try {
      await FlutterVolumeController.setVolume(volume.clamp(0.0, 1.0));
    } catch (_) {}
  }

  void _onInterrupted(AudioInterruptionEvent event) {
    if (event.begin) {
      final player = PlPlayerController.instance;
      switch (event.type) {
        case .duck:
          if (player != null && player.playerStatus.isPlaying) {
            if (PlatformUtils.isOhos) {
              _duckedOhos = true;
              player.setVolumeCapped(
                player.videoPlayerController,
                (Pref.playerVolume / 100) * 0.5,
              );
            } else if (!_ducked) {
              final currentVolume = player.volume.value;
              _ducked = true;
              _preDuckVolume = currentVolume;
              final duckedVolume = (currentVolume * 0.5).clamp(
                0.0,
                player.maxVolume,
              );
              if (PlatformUtils.isDesktop) {
                player.setVolumeCapped(
                  player.videoPlayerController,
                  duckedVolume,
                );
              } else {
                player.setVolume(duckedVolume, showIndicator: false);
              }
            }
          }
        case .pause:
          final isAudioPlaying = videoPlayerServiceHandler?.isPlaying;
          if (isAudioPlaying != null) {
            if (isAudioPlaying()) {
              _shouldResume = true;
              videoPlayerServiceHandler?.onPause?.call();
            }
          } else if (player != null && player.playerStatus.isPlaying) {
            _shouldResume = true;
            player.pause(isInterrupt: true);
          }
        case .unknown:
          _shouldResume = false;
          final isAudioPlaying = videoPlayerServiceHandler?.isPlaying;
          if (isAudioPlaying != null) {
            if (isAudioPlaying()) {
              videoPlayerServiceHandler?.onPause?.call();
            }
          } else if (player != null && player.playerStatus.isPlaying) {
            player.pause(isInterrupt: true);
          }
      }
    } else {
      switch (event.type) {
        case .duck:
          final player = PlPlayerController.instance;
          if (PlatformUtils.isOhos) {
            if (_duckedOhos) {
              _duckedOhos = false;
              player?.setVolumeCapped(
                player.videoPlayerController,
                Pref.playerVolume / 100,
              );
            }
          } else if (_ducked) {
            final preDuckVolume = _preDuckVolume;
            if (PlatformUtils.isDesktop) {
              if (player != null && preDuckVolume != null) {
                player.setVolumeCapped(
                  player.videoPlayerController,
                  preDuckVolume.clamp(0.0, player.maxVolume),
                );
              }
            } else if (player != null) {
              final restored = (preDuckVolume ?? (player.volume.value * 2))
                  .clamp(0.0, player.maxVolume);
              player.setVolume(restored, showIndicator: false);
            } else if (preDuckVolume != null) {
              unawaited(_restoreMobileSystemVolume(preDuckVolume));
            }
            _ducked = false;
            _preDuckVolume = null;
          }
        case .pause:
          if (_shouldResume) {
            _shouldResume = false;
            videoPlayerServiceHandler?.onPlay?.call() ??
                PlPlayerController.instance?.play();
          }
        case .unknown:
      }
    }
  }
}
