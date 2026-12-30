import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:audio_session/audio_session.dart';

class AudioSessionHandler {
  AudioSession? _session;
  late final Future<AudioSession?> _initFuture;
  bool _shouldResume = false;
  bool _duckedOhos = false;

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

      session.interruptionEventStream.listen(_onInterrupted);

      // 耳机拔出暂停
      session.becomingNoisyEventStream.listen((_) {
        videoPlayerServiceHandler?.onPause?.call() ??
            PlPlayerController.pauseIfExists();
      });
      return session;
    } catch (_) {
      return null;
    }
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
            } else {
              player.setVolume(player.volume.value * 0.5, showIndicator: false);
            }
          }
        case .pause:
        case .unknown:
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
          } else {
            player?.setVolume(player.volume.value * 2, showIndicator: false);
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
