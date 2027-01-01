import 'dart:async' show Timer, StreamSubscription, unawaited;
import 'dart:io' show Platform;

import 'package:PiliPlus/main.dart' show ensureMediaKitInitialized;
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/services/shutdown_timer_service.dart'
    show shutdownTimerService;
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart' show playerHeaders;
import 'package:flutter/widgets.dart'
    show AnimationController, TickerProvider, BuildContext;
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';

mixin BaseAudioController<T>
    on GetxController, TickerProvider, BlockConfigMixin, BlockMixin {
  bool hasInit = false;
  Future<void>? _initPlayerFuture;
  int _openSeq = 0;
  static const int _maxErrorRecoveryAttempts = 3;
  int _errorRecoveryAttempts = 0;
  int _lastProgressSecForErrorReset = -1;
  bool _isRecoveringError = false;
  int _errorRecoveryGen = 0;
  Timer? _errorRecoveryTimer;
  Duration? _lastOpenStart;
  String? currentUrl;
  @override
  Player? player;
  List<StreamSubscription>? subscriptions;

  int? index;
  List<T>? playlist;
  final audioItem = Rxn<T>();

  Duration? start;
  VideoDetailController? videoDetailController;

  late bool isDragging = false;
  final RxInt position = RxInt(0);
  final RxInt duration = RxInt(0);

  Timer? _statusTimer;
  double? _lastVolume;
  bool _isDucked = false;
  late double speed = 1.0;
  PlayerStatus playerStatus = .paused;
  late final RxDouble desktopVolume = RxDouble(Pref.desktopVolume);
  late final Rx<PlayRepeat> playMode = switch (Pref.audioPlayMode) {
    .autoPlayRelated => PlayRepeat.listOrder,
    final mode => mode,
  }.obs;
  late final AnimationController animController;

  void didChangeDependencies(BuildContext context) {}

  void _bindServiceHandler() {
    if (isClosed) return;
    videoPlayerServiceHandler
      ?..onPlay = onPlay
      ..onPause = onPause
      ..onDuck = onDuck
      ..onSeek = onSeek
      ..onSetSpeed = setSpeed
      ..onSkipToNext = playNext
      ..onSkipToPrevious = playPrev
      ..isPlaying = (() => player?.state.playing ?? false)
      ..hasEpisodes = (() => playlist != null && playlist!.length > 1);
  }

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    if (args['start'] case Duration start) {
      this.start = start;
    }
    if (args['heroTag'] case String heroTag) {
      try {
        videoDetailController = Get.find<VideoDetailController>(tag: heroTag);
      } catch (_) {}
    }

    _bindServiceHandler();
    unawaited(setupServiceLocator().then((_) => _bindServiceHandler()));

    animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );

    if (shutdownTimerService.isActive) {
      shutdownTimerService
        ..onPause = onPause
        ..isPlaying = isPlaying;
    }
  }

  Future<void> setSpeed(double value) async {
    if (isClosed || !value.isFinite || value <= 0) return;
    if (player case final player?) {
      speed = value.clamp(0.5, 2.0).toDouble();
      await player.setRate(speed);
      if (!isClosed) {
        updatePlaybackState();
      }
    }
  }

  void toggleVolume() {
    if (_lastVolume == null) {
      _lastVolume = desktopVolume.value;
      setVolume(0, clearLastVolme: false);
    } else {
      setVolume(_lastVolume!);
    }
  }

  void onDuck(bool ducked) {
    _isDucked = ducked;
    final currentPlayer = player;
    if (isClosed || currentPlayer == null) return;
    final baseVolume = PlatformUtils.isDesktop
        ? desktopVolume.value * 100
        : Pref.playerVolume.toDouble();
    currentPlayer.setVolume(ducked ? baseVolume * 0.5 : baseVolume);
  }

  void setVolume(double volume, {bool clearLastVolme = true}) {
    if (clearLastVolme) {
      _lastVolume = null;
    }
    desktopVolume.value = volume;
    player?.setVolume(_isDucked ? volume * 50 : volume * 100);
  }

  void syncVolume([_]) {
    final volume = desktopVolume.value;
    PlPlayerController.instance
      ?..volume.value = volume
      ..videoPlayerController?.setVolume(volume * 100);
    GStorage.setting.put(SettingBoxKey.desktopVolume, volume.toPrecision(3));
  }

  void startStatusTimer() {
    _statusTimer?.cancel();
    _statusTimer = Timer(
      const Duration(milliseconds: 500),
      updatePlaybackState,
    );
  }

  void stopStatusTimer() {
    _statusTimer?.cancel();
    _statusTimer = null;
  }

  bool isPlaying() {
    return player?.state.playing ?? false;
  }

  Future<void> onPlay() async {
    if (isClosed || player == null) return;
    final granted = await audioSessionHandler?.setActive(true);
    if (PlatformUtils.isMobile && granted == false) return;
    if (isClosed || player == null) return;
    await player!.play();
  }

  Future<void> onPause({bool isInterrupt = false}) async {
    if (isClosed || player == null) return;
    await player!.pause();
    if (isClosed) return;
    final pl = PlPlayerController.instance;
    if (!isInterrupt &&
        pl?.playerStatus.isPlaying != true &&
        !(pl?.isStartingPlayback ?? false)) {
      await audioSessionHandler?.setActive(false);
    }
  }

  Future<void>? playOrPause() {
    if (player == null) return null;
    if (player!.state.playing) {
      return onPause();
    } else {
      return onPlay();
    }
  }

  @override
  Future<void>? onSeek(Duration duration) {
    updatePlaybackState(position: duration);
    return player?.seek(duration);
  }

  void updateCurrItem(T item) {
    audioItem.value = item;
  }

  bool? _grpcHeader;

  void _setMediaHeaderIfNeeded(bool grpc) {
    if (isFileSource || _grpcHeader == grpc) return;
    _grpcHeader = grpc;
    final (String userAgent, String? referer) = playerHeaders(grpc);
    player!.setMediaHeader(
      userAgent: userAgent,
      // mpv cannot clear referer option
      headers: {'Referer': ?referer},
    );
  }

  void cancelPendingErrorRecovery({bool clearStart = true}) {
    _errorRecoveryGen++;
    _errorRecoveryTimer?.cancel();
    _errorRecoveryTimer = null;
    _errorRecoveryAttempts = 0;
    _lastProgressSecForErrorReset = -1;
    _isRecoveringError = false;
    _lastOpenStart = null;
    if (clearStart) {
      start = null;
    }
  }

  Future<bool> onPlaybackError(String error) async => false;

  bool _isRecoverableNetworkError(String error) {
    if (error.isEmpty ||
        error.startsWith('Could not open codec') ||
        error.startsWith('Failed to open file')) {
      return false;
    }
    return error.startsWith('Failed to open https://') ||
        error.startsWith('Failed to open http://') ||
        error.startsWith('Can not open external file https://') ||
        error.startsWith('Can not open external file http://') ||
        error.startsWith('tcp: ffurl_read returned ') ||
        error.startsWith('http:') ||
        error.startsWith('tls:') ||
        error.contains('HTTP error') ||
        error.contains('Server returned 403') ||
        error.contains('Server returned 404') ||
        error.contains('Server returned 410') ||
        PlatformUtils.isOhos;
  }

  Future<void> _replayCurrent() async {
    if (isClosed || player == null) return;
    final seq = _openSeq;
    if (!PlatformUtils.isOhos) {
      await player?.seek(Duration.zero);
      if (isClosed || player == null || seq != _openSeq) return;
    }
    await onPlay();
  }

  Future<void> onOpenMedia(
    String url, {
    bool grpc = true,
    Map<String, String>? extras,
    bool resetErrorCount = true,
  }) async {
    final seq = ++_openSeq;
    currentUrl = url;
    if (resetErrorCount) {
      cancelPendingErrorRecovery(clearStart: false);
    } else {
      _errorRecoveryTimer?.cancel();
      _errorRecoveryTimer = null;
    }
    _lastOpenStart = start;
    await _initPlayerIfNeeded();
    if (isClosed || player == null || seq != _openSeq) return;
    _setMediaHeaderIfNeeded(grpc);
    final mediaExtras = extras == null || extras.isEmpty
        ? const {'vid': 'no'}
        : <String, String>{...extras, 'vid': 'no'};
    await player!.open(
      Media(url, start: start, extras: mediaExtras),
      play: false,
    );
    if (isClosed || player == null || seq != _openSeq) return;
    start = null;
    await onPlay();
    if (isClosed || player == null || seq != _openSeq) return;
    if (enableBlock) {
      unawaited(initSkip());
    }
  }

  void updatePlaybackState({Duration? position, String? debugLabel}) {
    videoPlayerServiceHandler?.onUpdateState(
      playerStatus,
      player?.state.buffering ?? false,
      false,
      position: position ?? player?.state.position ?? .zero,
      speed: speed,
      debugLabel: debugLabel,
    );
  }

  Future<void> _initPlayerIfNeeded() {
    if (player != null) return Future.value();
    return _initPlayerFuture ??= _initPlayer().whenComplete(() {
      if (player == null) {
        _initPlayerFuture = null;
      }
    });
  }

  Future<void> _initPlayer() async {
    assert(player == null && subscriptions == null);
    ensureMediaKitInitialized();
    final locatorFuture = setupServiceLocator();
    hasInit = true;
    final created = await Player.create(
      configuration: PlayerConfiguration(
        options: {
          'volume': PlatformUtils.isDesktop
              ? (desktopVolume.value * 100).toString()
              : Pref.playerVolume.toString(),
          if (Platform.isAndroid) 'ao': Pref.audioOutput,
          if (!PlatformUtils.isOhos && !isFileSource) ...const {
            'stream-lavf-o':
                'reconnect=1,reconnect_streamed=1,reconnect_delay_max=3',
            'network-timeout': '10',
          },
          ...Pref.initBuffer(),
          'vid': 'no',
        },
      ),
    );
    await locatorFuture;
    if (isClosed) {
      created.dispose();
      return;
    }
    _bindServiceHandler();
    player = created;
    final stream = created.stream;
    subscriptions = [
      stream.position.listen((position) {
        if (isClosed || isDragging) return;
        final seconds = position.inSeconds;
        if (seconds != this.position.value) {
          if (seconds == 0 && playerStatus.isPlaying) {
            updatePlaybackState(position: position);
          }
          if (playerStatus.isPlaying && seconds > 0) {
            if (_lastProgressSecForErrorReset >= 0 &&
                seconds != _lastProgressSecForErrorReset) {
              _errorRecoveryAttempts = 0;
              _lastOpenStart = null;
            }
            _lastProgressSecForErrorReset = seconds;
          }
          this.position.value = seconds;
          videoDetailController?.playedTime = position;
        }
      }),
      stream.duration.listen((duration) {
        if (isClosed) return;
        this.duration.value = duration.inSeconds;
        if (duration > Duration.zero &&
            enableBlock &&
            blockListener == null) {
          unawaited(initSkip());
        }
      }),
      stream.playing.listen((playing) {
        if (isClosed) return;
        if (playing) {
          animController.forward();
          playerStatus = .playing;
          stopStatusTimer();
          updatePlaybackState();
        } else {
          animController.reverse();
          playerStatus = .paused;
          startStatusTimer();
        }
      }),
      stream.buffering.listen((bool buffering) {
        if (isClosed) return;
        if (!playerStatus.isCompleted) {
          stopStatusTimer();
          updatePlaybackState();
        }
      }),
      stream.error.listen((String error) {
        if (isClosed || player == null) return;
        if (!isFileSource && !_isRecoverableNetworkError(error)) return;
        if (_isRecoveringError || _errorRecoveryTimer?.isActive == true) return;
        if (_errorRecoveryAttempts >= _maxErrorRecoveryAttempts) return;
        _errorRecoveryAttempts++;
        final gen = _errorRecoveryGen;
        if (isFileSource) {
          _isRecoveringError = true;
          onPlaybackError(error)
              .catchError((Object _) => false)
              .then((handled) {
                if (!handled && gen == _errorRecoveryGen) {
                  start = null;
                }
              })
              .whenComplete(() {
                if (gen == _errorRecoveryGen) {
                  _isRecoveringError = false;
                }
              });
          return;
        }
        final seq = _openSeq;
        _errorRecoveryTimer = Timer(
          Duration(milliseconds: 500 * _errorRecoveryAttempts),
          () {
            _errorRecoveryTimer = null;
            if (isClosed ||
                player == null ||
                seq != _openSeq ||
                gen != _errorRecoveryGen) {
              return;
            }
            _isRecoveringError = true;
            final currentPos = player!.state.position;
            if (currentPos > Duration.zero) {
              start ??= currentPos;
            } else if (_lastOpenStart != null &&
                _lastOpenStart! > Duration.zero) {
              start ??= _lastOpenStart;
            }
            onPlaybackError(error)
                .catchError((Object _) => false)
                .then((handled) {
                  if (!handled && seq == _openSeq && gen == _errorRecoveryGen) {
                    start = null;
                  }
                })
                .whenComplete(() {
                  if (gen == _errorRecoveryGen) {
                    _isRecoveringError = false;
                  }
                });
          },
        );
      }),
      stream.completed.listen((completed) {
        if (isClosed || player == null) return;
        if (completed) {
          videoDetailController?.playedTime = player!.state.duration;
          playerStatus = .completed;
          startStatusTimer();
          if (shutdownTimerService.isWaiting) {
            shutdownTimerService.handleWaiting();
          } else {
            switch (playMode.value) {
              case .pause:
                break;
              case .listOrder:
                playNext();
                break;
              case .singleCycle:
                unawaited(_replayCurrent());
                break;
              case .listCycle:
                if (!playNext()) {
                  if (index != null && index != 0 && playlist != null) {
                    playIndex(0);
                  } else {
                    unawaited(_replayCurrent());
                  }
                }
                break;
              case .autoPlayRelated:
                playNext();
                break;
            }
          }
        }
      }),
    ];
  }

  bool playPrev();

  bool playNext();

  void playIndex(int index);

  @override
  BlockConfigMixin get blockConfig => this;

  @override
  int get currPosInMilliseconds => player?.state.position.inMilliseconds ?? 0;

  @override
  int? get timeLength => player?.state.duration.inMilliseconds ?? 0;

  @override
  bool get autoPlay => true;

  @override
  bool get preInitPlayer => true;

  @override
  void onClose() {
    stopStatusTimer();
    cancelPendingErrorRecovery();
    final ownsShutdownTimer = shutdownTimerService.onPause == onPause;
    if (ownsShutdownTimer) {
      shutdownTimerService.onPause = null;
    }
    if (shutdownTimerService.isPlaying == isPlaying) {
      shutdownTimerService.isPlaying = null;
    }
    if (ownsShutdownTimer && PlPlayerController.instance == null) {
      shutdownTimerService.reset();
    }
    videoPlayerServiceHandler
      ?..onPlay = null
      ..onPause = null
      ..onDuck = null
      ..onSeek = null
      ..onSetSpeed = null
      ..onSkipToNext = null
      ..onSkipToPrevious = null
      ..isPlaying = null
      ..hasEpisodes = null;
    notifyVideoDetailDispose(hashCode.toString());
    videoPlayerServiceHandler?.clearIfNeeded();
    final pl = PlPlayerController.instance;
    if (pl?.playerStatus.isPlaying != true &&
        !(pl?.isStartingPlayback ?? false)) {
      audioSessionHandler?.setActive(false);
    }
    subscriptions?.forEach((e) => e.cancel());
    subscriptions?.clear();
    subscriptions = null;
    _initPlayerFuture = null;
    player?.dispose();
    player = null;
    animController.dispose();
    videoDetailController = null;
    super.onClose();
  }
}
