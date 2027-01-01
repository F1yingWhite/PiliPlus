import 'dart:async' show Completer, StreamSubscription;

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:audio_session/audio_session.dart';

class AudioSessionHandler {
  AudioSession? _session;
  Future<AudioSession?>? _initFuture;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _becomingNoisySub;
  bool _shouldResume = false;
  bool _ducked = false;
  bool _duckedAudio = false;
  double? _preDuckVolume;
  int _activeSeq = 0;
  bool _desiredActive = false;
  Future<void> _activeChain = Future<void>.value();

  void _restoreDuck() {
    if (_duckedAudio) {
      _duckedAudio = false;
      videoPlayerServiceHandler?.onDuck?.call(false);
    }
    if (_ducked) {
      _ducked = false;
      final preDuckVolume = _preDuckVolume;
      _preDuckVolume = null;
      final player = PlPlayerController.instance;
      if (player != null) {
        if (PlatformUtils.isDesktop) {
          if (preDuckVolume != null) {
            player.setVolumeCapped(
              player.videoPlayerController,
              preDuckVolume.clamp(0.0, player.maxVolume),
            );
          }
        } else {
          player.setVolumeCapped(
            player.videoPlayerController,
            Pref.playerVolume / 100,
          );
        }
      }
    }
  }

  Future<bool> setActive(bool active) {
    final seq = ++_activeSeq;
    _desiredActive = active;
    _shouldResume = false;
    _restoreDuck();

    final completer = Completer<bool>();
    _activeChain = _activeChain.then((_) async {
      if (seq != _activeSeq) {
        completer.complete(false);
        return;
      }
      try {
        final session = _session ?? await _ensureInit();
        if (seq != _activeSeq) {
          completer.complete(false);
          return;
        }
        if (session == null) {
          completer.complete(true);
          return;
        }
        final granted = await session.setActive(_desiredActive);
        if (seq != _activeSeq) {
          completer.complete(false);
          return;
        }
        completer.complete(granted);
      } catch (_) {
        if (!completer.isCompleted) {
          completer.complete(seq == _activeSeq);
        }
      }
    });
    return completer.future;
  }

  AudioSessionHandler() {
    _ensureInit();
  }

  Future<AudioSession?> _ensureInit() {
    if (_session != null) {
      return Future<AudioSession?>.value(_session);
    }
    return _initFuture ??= initSession().then((session) {
      if (session == null) {
        _initFuture = null;
      }
      return session;
    });
  }

  Future<AudioSession?> initSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());

      await _interruptionSub?.cancel();
      _interruptionSub = session.interruptionEventStream.listen(_onInterrupted);

      // 耳机拔出暂停
      await _becomingNoisySub?.cancel();
      _becomingNoisySub = session.becomingNoisyEventStream.listen((_) {
        _shouldResume = false;
        videoPlayerServiceHandler?.onPause?.call() ??
            PlPlayerController.pauseIfExists();
      });
      _session = session;
      return session;
    } catch (_) {
      _session = null;
      return null;
    }
  }

  Future<void> dispose() async {
    await _interruptionSub?.cancel();
    _interruptionSub = null;
    await _becomingNoisySub?.cancel();
    _becomingNoisySub = null;
  }

  void _onInterrupted(AudioInterruptionEvent event) {
    if (event.begin) {
      final player = PlPlayerController.instance;
      switch (event.type) {
        case .duck:
          final onDuck = videoPlayerServiceHandler?.onDuck;
          final isAudioPlaying = videoPlayerServiceHandler?.isPlaying;
          if (onDuck != null && isAudioPlaying != null) {
            if (!_duckedAudio && isAudioPlaying()) {
              _duckedAudio = true;
              onDuck(true);
            }
          } else if (player != null && player.playerStatus.isPlaying) {
            if (!_ducked) {
              _ducked = true;
              if (PlatformUtils.isDesktop) {
                final currentVolume = player.volume.value;
                _preDuckVolume = currentVolume;
                player.setVolumeCapped(
                  player.videoPlayerController,
                  (currentVolume * 0.5).clamp(0.0, player.maxVolume),
                );
              } else {
                player.setVolumeCapped(
                  player.videoPlayerController,
                  (Pref.playerVolume / 100) * 0.5,
                );
              }
            }
          }
        case .pause:
          _restoreDuck();
          final isAudioPlaying = videoPlayerServiceHandler?.isPlaying;
          if (isAudioPlaying != null) {
            if (isAudioPlaying()) {
              _shouldResume = true;
              videoPlayerServiceHandler?.onPause?.call(isInterrupt: true);
            }
          } else if (player != null && player.playerStatus.isPlaying) {
            _shouldResume = true;
            player.pause(isInterrupt: true);
          }
        case .unknown:
          _restoreDuck();
          _shouldResume = false;
          final isAudioPlaying = videoPlayerServiceHandler?.isPlaying;
          if (isAudioPlaying != null) {
            if (isAudioPlaying()) {
              videoPlayerServiceHandler?.onPause?.call(isInterrupt: true);
            }
          } else if (player != null && player.playerStatus.isPlaying) {
            player.pause(isInterrupt: true);
          }
      }
    } else {
      switch (event.type) {
        case .duck:
          _restoreDuck();
        case .pause:
          if (_shouldResume) {
            _shouldResume = false;
            final onPlay = videoPlayerServiceHandler?.onPlay;
            if (onPlay != null) {
              onPlay();
            } else {
              final player = PlPlayerController.instance;
              if (player != null &&
                  (player.visible ||
                      player.continuePlayInBackground.value ||
                      player.isPipMode)) {
                player.play();
              }
            }
          }
        case .unknown:
      }
    }
  }
}
