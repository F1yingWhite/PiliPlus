import 'dart:async' show unawaited;
import 'dart:io' show File, Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pb.dart' show DetailItem;
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/ohos/avsession_helper.dart';
import 'package:PiliPlus/utils/ohos/pip_helper.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/permission_handler.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_service_mpris/audio_service_mpris.dart';
import 'package:collection/collection.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_instance/src/extension_instance.dart';
import 'package:jni/jni.dart' show JStringExtension;
import 'package:path/path.dart' as path;

const _fastForwardInterval = Duration(seconds: 10);
const _rewindInterval = Duration(seconds: 10);
const _kAndroidNotifPermRequestedKey = 'androidNotifPermRequested';

Future<VideoPlayerServiceHandler> initAudioService() {
  if (PlatformUtils.isOhos) {
    return Future.value(VideoPlayerServiceHandler().._initOhosAvSession());
  }
  if (Platform.isLinux) {
    AudioServiceMpris.init(
      dBusName: 'com.example.piliplus.audio',
      identity: Constants.appName,
      desktopEntry: 'com.example.piliplus',
      canGoNext: true,
      canGoPrevious: true,
      canPlay: true,
      canPause: true,
      canControl: true,
    );
  }
  return AudioService.init(
    builder: VideoPlayerServiceHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.piliplus.audio',
      androidNotificationChannelName: 'Audio Service ${Constants.appName}',
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: false,
      fastForwardInterval: _fastForwardInterval,
      rewindInterval: _rewindInterval,
      artDownscaleWidth: 384,
      artDownscaleHeight: 384,
      androidNotificationChannelDescription: 'Media notification channel',
      androidNotificationIcon: 'drawable/ic_notification_icon',
    ),
  );
}

typedef _StatusConfig = (
  PlayerStatus status,
  bool isBuffering,
  bool isLive,
  double speed,
);

const _skipToPrevious = MediaControl(
  androidIcon: 'drawable/ic_player_skip_previous',
  label: 'Previous',
  action: .skipToPrevious,
);

const _skipToNext = MediaControl(
  androidIcon: 'drawable/ic_player_skip_next',
  label: 'Next',
  action: .skipToNext,
);

class VideoPlayerServiceHandler extends BaseAudioHandler with SeekHandler {
  VideoPlayerServiceHandler() {
    // Android 14 dispatches volume keys from the activity straight to the
    // session without checking canHandleVolumeKey(), so a FIXED remote
    // session swallows them there. Only verified to fall back on Android 16.
    if (Platform.isAndroid && DeviceUtils.sdkInt >= 36) {
      final jStr = AndroidHelper.manufacturer();
      if (jStr != null &&
          jStr.toDartString(releaseOriginal: true).toLowerCase() == 'vivo') {
        androidPlaybackInfo.add(
          RemoteAndroidPlaybackInfo(
            volumeControlType: .fixed,
            maxVolume: 100,
            volume: 50,
          ),
        );
      }
    }
  }

  static final List<MediaItem> _item = [];
  bool _enableBackgroundPlay = Pref.enableBackgroundPlay;
  bool _notifPermChecked = false;
  bool _ohosSessionActive = false;
  bool _stopped = false;

  bool get enableBackgroundPlay => _enableBackgroundPlay;
  set enableBackgroundPlay(bool value) {
    if (_enableBackgroundPlay == value) return;
    _enableBackgroundPlay = value;
    if (!value && _hasActiveSession) {
      clear();
    }
  }

  bool Function()? isPlaying;
  Future<void>? Function()? onPlay;
  Future<void>? Function({bool isInterrupt})? onPause;
  void Function(bool ducked)? onDuck;
  Future<void>? Function(Duration position)? onSeek;
  Future<void> Function(double speed)? onSetSpeed;
  void Function()? onSkipToNext;
  void Function()? onSkipToPrevious;
  bool Function()? hasEpisodes;

  void _initOhosAvSession() {
    OhosAvSessionHelper.listenCommands((
      command, {
      int? positionMs,
      int? deltaMs,
    }) {
      switch (command) {
        case 'play':
          unawaited(play());
        case 'pause':
          unawaited(pause());
        case 'stop':
          unawaited(stop());
        case 'next':
          unawaited(skipToNext());
        case 'previous':
          unawaited(skipToPrevious());
        case 'seek':
          if (positionMs != null) {
            unawaited(
              seek(Duration(milliseconds: positionMs < 0 ? 0 : positionMs)),
            );
          }
        case 'fastForward':
          if (deltaMs != null && deltaMs != 0) {
            unawaited(_seekRelative(Duration(milliseconds: deltaMs.abs())));
          } else {
            unawaited(fastForward());
          }
        case 'rewind':
          if (deltaMs != null && deltaMs != 0) {
            unawaited(_seekRelative(Duration(milliseconds: -deltaMs.abs())));
          } else {
            unawaited(rewind());
          }
      }
    });
  }

  bool get _ohosKeepBackground =>
      enableBackgroundPlay &&
      (onPlay != null ||
          (PlPlayerController.instance?.continuePlayInBackground.value ??
              Pref.continuePlayInBackground));

  void _syncOhosAvSession({
    required MediaItem item,
    required AudioProcessingState state,
    required bool playing,
    required bool isLive,
    required Duration position,
    required double speed,
    required bool hasEpisodes,
  }) {
    if (!PlatformUtils.isOhos || !enableBackgroundPlay) return;
    _ohosSessionActive = true;
    final effectiveLive = isLive || (item.isLive ?? false);
    final durationMs = effectiveLive ? 0 : (item.duration?.inMilliseconds ?? 0);
    final posMs = effectiveLive
        ? 0
        : (position.inMilliseconds < 0 ? 0 : position.inMilliseconds);
    unawaited(
      OhosAvSessionHelper.updateSession(
        assetId: item.id,
        title: item.title,
        artist: item.artist ?? '',
        mediaImage: item.artUri?.toString() ?? '',
        durationMs: durationMs > 0 ? durationMs : 0,
        positionMs: posMs,
        speed: speed,
        playing: playing,
        buffering: state == AudioProcessingState.buffering,
        completed: state == AudioProcessingState.completed,
        isLive: effectiveLive,
        canSkipNext: hasEpisodes && !effectiveLive,
        canSkipPrev: hasEpisodes && !effectiveLive,
        keepBackground: _ohosKeepBackground,
      ),
    );
  }

  void syncOhosBackgroundAudio() {
    if (!PlatformUtils.isOhos || !_ohosSessionActive) return;
    final current = playbackState.isClosed ? null : playbackState.value;
    final isActivePlayback = current != null && current.playing;
    unawaited(
      OhosAvSessionHelper.setBackgroundAudio(
        _ohosKeepBackground && isActivePlayback,
      ),
    );
  }

  void _releaseOhosAvSession() {
    if (!PlatformUtils.isOhos || !_ohosSessionActive) return;
    _ohosSessionActive = false;
    unawaited(OhosAvSessionHelper.release());
  }

  void _ensureAndroidNotificationPermission() {
    if (!Platform.isAndroid || _notifPermChecked || DeviceUtils.sdkInt < 33) {
      return;
    }
    _notifPermChecked = true;
    try {
      if (GStorage.setting.get(
            _kAndroidNotifPermRequestedKey,
            defaultValue: false,
          ) ==
          true) {
        return;
      }
    } catch (_) {
      return;
    }
    unawaited(() async {
      try {
        final status = await Permission.notification.status;
        if (status.isDenied) {
          final req = await Permission.notification.request();
          if (req.isGranted &&
              !mediaItem.isClosed &&
              mediaItem.valueOrNull != null &&
              !playbackState.isClosed &&
              playbackState.value.processingState !=
                  AudioProcessingState.idle) {
            mediaItem.add(mediaItem.valueOrNull);
          }
        }
        await GStorage.setting.put(_kAndroidNotifPermRequestedKey, true);
      } catch (_) {}
    }());
  }

  @override
  Future<void> play() {
    return onPlay?.call() ??
        PlPlayerController.playIfExists() ??
        Future.syncValue(null);
  }

  @override
  Future<void> pause() {
    return onPause?.call() ??
        PlPlayerController.pauseIfExists() ??
        Future.syncValue(null);
  }

  CommonIntroController? _findIntroController() {
    final playOwner = PlPlayerController.playOwner;
    if (playOwner != null) {
      final tag = playOwner.tag;
      try {
        return switch (playOwner.type) {
          const (UgcIntroController) => Get.find<UgcIntroController>(tag: tag),
          const (PgcIntroController) => Get.find<PgcIntroController>(tag: tag),
          const (LocalIntroController) => Get.find<LocalIntroController>(
            tag: tag,
          ),
          _ => null,
        };
      } catch (_) {}
    }
    return null;
  }

  @override
  Future<void> skipToNext() {
    final func = onSkipToNext ?? _findIntroController()?.nextPlay;
    return func == null ? Future.syncValue(null) : Future.sync(func);
  }

  @override
  Future<void> skipToPrevious() {
    final func = onSkipToPrevious ?? _findIntroController()?.prevPlay;
    return func == null ? Future.syncValue(null) : Future.sync(func);
  }

  @override
  Future<void> stop() async {
    _stopped = true;
    _lastPos = null;
    _lastConfig = null;
    _lastPipActionState = null;
    await pause();
    await audioSessionHandler?.setActive(false);
    _releaseOhosAvSession();
    if (!playbackState.isClosed) {
      playbackState.add(
        playbackState.value.copyWith(
          processingState: .idle,
          playing: false,
        ),
      );
    }
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) {
    if (onSeek == null && PlPlayerController.instance?.isLive == true) {
      return Future.syncValue(null);
    }
    return onSeek?.call(position) ??
        PlPlayerController.seekToIfExists(position) ??
        Future.syncValue(null);
  }

  @override
  Future<void> setSpeed(double speed) {
    return onSetSpeed?.call(speed) ??
        PlPlayerController.instance?.setPlaybackSpeed(speed) ??
        Future.syncValue(null);
  }

  @override
  Future<void> fastForward() => _seekRelative(_fastForwardInterval);

  @override
  Future<void> rewind() => _seekRelative(-_rewindInterval);

  Future<void> _seekRelative(Duration offset) {
    if (onSeek == null && PlPlayerController.instance?.isLive == true) {
      return Future.syncValue(null);
    }
    final currentPos = playbackState.isClosed
        ? Duration.zero
        : playbackState.value.position;
    var newPosition = currentPos + offset;
    if (newPosition < Duration.zero) {
      newPosition = Duration.zero;
    }
    final duration = mediaItem.isClosed
        ? null
        : mediaItem.valueOrNull?.duration;
    if (duration != null &&
        duration > Duration.zero &&
        newPosition > duration) {
      newPosition = duration;
    }
    return seek(newPosition);
  }

  @override
  Future<void> onTaskRemoved() async {
    if (!playbackState.isClosed && !playbackState.value.playing) {
      await stop();
    }
  }

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) {
    try {
      switch (name) {
        case 'ACTION_DM':
          final tag = PlPlayerController.playOwner!.tag;
          Get.find<LiveRoomController>(tag: tag).toggleDanmaku();
        case 'ACTION_REFRESH':
          final tag = PlPlayerController.playOwner!.tag;
          Get.find<LiveRoomController>(tag: tag).queryLiveUrl();
        default:
      }
    } catch (_) {}
    return Future.syncValue(null);
  }

  void setMediaItem(MediaItem newMediaItem) {
    if (!enableBackgroundPlay) return;
    // if (kDebugMode) {
    //   debugPrint("此时调用栈为：");
    //   debugPrint(newMediaItem);
    //   debugPrint(newMediaItem.title);
    //   debugPrint(StackTrace.current.toString());
    // }
    if (!mediaItem.isClosed) mediaItem.add(newMediaItem);
    if (PlatformUtils.isOhos &&
        _ohosSessionActive &&
        !playbackState.isClosed) {
      final current = playbackState.value;
      final isLive = newMediaItem.isLive ?? false;
      _syncOhosAvSession(
        item: newMediaItem,
        state: current.processingState,
        playing: current.playing,
        isLive: isLive,
        position: current.position,
        speed: current.speed,
        hasEpisodes: !isLive && _hasEpisodes,
      );
    }
  }

  Duration? _lastPos;
  _StatusConfig? _lastConfig;
  (bool, bool)? _lastPipActionState;
  void onUpdateState(
    PlayerStatus status,
    bool isBuffering,
    bool isLive, {
    required Duration position,
    required double speed,
    String? debugLabel,
  }) {
    if (!enableBackgroundPlay || _item.isEmpty) {
      return;
    }

    if (onPlay != null && debugLabel == 'onVideoPaused') return;

    if (status == PlayerStatus.playing) {
      _stopped = false;
    } else if (_stopped) {
      return;
    }

    final newConfig = (status, isBuffering, isLive, speed);
    if (_lastConfig == newConfig && _lastPos != null) {
      final pos = position.inSeconds;
      final lastPos = _lastPos!.inSeconds;
      _lastPos = position;
      if (pos == lastPos && pos != 0) return;
    } else {
      _lastPos = position;
    }
    _lastConfig = newConfig;

    final AudioProcessingState processingState;
    final bool playing;
    switch (status) {
      case .completed:
        playing = false;
        processingState = .completed;
      case .playing:
        playing = true;
        processingState = isBuffering ? .buffering : .ready;
      case .paused:
        playing = false;
        processingState = isBuffering ? .buffering : .ready;
    }
    _updateState(
      processingState,
      playing,
      isLive,
      position: position,
      speed: speed,
    );
  }

  bool get _hasEpisodes {
    return hasEpisodes?.call() ?? _findIntroController()?.hasEpisodes ?? false;
  }

  void _updateState(
    AudioProcessingState state,
    bool playing,
    bool isLive, {
    required Duration position,
    required double speed,
  }) {
    final hasEpisodes = !isLive && _hasEpisodes;
    if (!playbackState.isClosed) {
      playbackState.add(
        playbackState.value.copyWith(
          processingState: state,
          updatePosition: position,
          speed: speed,
          controls: [
            if (hasEpisodes) _skipToPrevious,
            if (isLive) _refresh else _rewind,
            if (playing) _pause else _play,
            if (isLive) _dm else _fastForward,
            if (hasEpisodes) _skipToNext,
          ],
          androidCompactActionIndices: hasEpisodes
              ? const [0, 2, 4]
              : const [0, 1, 2],
          playing: playing,
          systemActions: isLive ? const {} : const {.seek},
        ),
      );
    }
    if (Platform.isAndroid && playing) {
      _ensureAndroidNotificationPermission();
    }
    if (PlatformUtils.isOhos) {
      if (state == AudioProcessingState.idle) {
        _releaseOhosAvSession();
      } else if (!mediaItem.isClosed) {
        if (mediaItem.valueOrNull case final item?) {
          _syncOhosAvSession(
            item: item,
            state: state,
            playing: playing,
            isLive: isLive,
            position: position,
            speed: speed,
            hasEpisodes: hasEpisodes,
          );
        }
      }
    }
    if (Platform.isAndroid) {
      if (onPlay == null &&
          (AndroidHelper.isPipMode ||
              (PlPlayerController.instance?.isAutoEnterPip == true &&
                  PlPlayerController.instance?.visible == true))) {
        final pipActionState = (isLive, playing);
        if (_lastPipActionState != pipActionState) {
          if (PlatformDispatcher.instance.engineId case final engineId?) {
            _lastPipActionState = pipActionState;
            AndroidHelper.updatePipActions(
              engineId,
              isLive,
              playing,
            );
          }
        }
      } else {
        _lastPipActionState = null;
      }
    } else if (PlatformUtils.isOhos && OhosPipHelper.isActive) {
      OhosPipHelper.updateState(
        isPlaying: playing,
        isLive: isLive,
      );
    }
  }

  static Duration? _positiveDurationSec(int? sec) =>
      sec != null && sec > 0 ? Duration(seconds: sec) : null;

  static Duration? _positiveDurationMs(int? ms) =>
      ms != null && ms > 0 ? Duration(milliseconds: ms) : null;

  void onVideoDetailChange(
    dynamic data,
    int cid,
    String herotag, {
    String? artist,
    String? cover,
  }) {
    if (!enableBackgroundPlay) return;
    // if (kDebugMode) {
    //   debugPrint('当前调用栈为：');
    //   debugPrint(StackTrace.current);
    // }
    if (data == null) return;

    Uri? getUri(String? cover) {
      final url = ImageUtils.safeThumbnailUrl(cover);
      return url.isEmpty ? null : Uri.tryParse(url);
    }

    late final id = '$cid$herotag';
    final MediaItem mediaItem;
    switch (data) {
      case VideoDetailData(:final pages):
        if (pages != null && pages.length > 1) {
          final current = pages.firstWhereOrNull((e) => e.cid == cid);
          mediaItem = MediaItem(
            id: id,
            title: current?.part?.isNotEmpty == true
                ? current!.part!
                : (data.title ?? ''),
            album: data.title,
            artist: data.owner?.name,
            duration: _positiveDurationSec(current?.duration),
            artUri: getUri(data.pic),
          );
        } else {
          mediaItem = MediaItem(
            id: id,
            title: data.title ?? '',
            artist: data.owner?.name,
            duration: _positiveDurationSec(data.duration),
            artUri: getUri(data.pic),
          );
        }
      case EpisodeItem():
        mediaItem = MediaItem(
          id: id,
          title: data.showTitle ?? data.longTitle ?? data.title ?? '',
          artist: artist,
          duration: data.from == 'pugv'
              ? _positiveDurationSec(data.duration)
              : _positiveDurationMs(data.duration),
          artUri: getUri(data.cover),
        );
      case RoomInfoH5Data():
        mediaItem = MediaItem(
          id: id,
          title: data.roomInfo?.title ?? '',
          artist: data.anchorInfo?.baseInfo?.uname,
          artUri: getUri(data.roomInfo?.cover),
          isLive: true,
        );
      case Part():
        mediaItem = MediaItem(
          id: id,
          title: data.part ?? '',
          artist: artist,
          duration: _positiveDurationSec(data.duration),
          artUri: getUri(cover),
        );
      case DetailItem(:final arc):
        mediaItem = MediaItem(
          id: id,
          title: arc.title,
          artist: data.owner.name,
          duration: _positiveDurationSec(arc.duration.toInt()),
          artUri: getUri(arc.cover),
        );
      case BiliDownloadEntryInfo():
        final coverFile = File(
          path.join(data.entryDirPath, PathUtils.coverName),
        );
        mediaItem = MediaItem(
          id: id,
          title: data.showTitle,
          artist: data.ownerName,
          duration: _positiveDurationMs(data.totalTimeMilli),
          artUri: getUri(data.cover),
        );
        // ignore: avoid_slow_async_io
        coverFile.exists().then((exists) {
          if (!exists || !enableBackgroundPlay || _item.isEmpty) return;
          final idx = _item.lastIndexWhere((item) => item.id == id);
          if (idx == -1) return;
          final updated = _item[idx].copyWith(artUri: coverFile.absolute.uri);
          _item[idx] = updated;
          if (idx == _item.length - 1) {
            setMediaItem(updated);
          }
        }).catchError((_) {});
      default:
        return;
    }
    _stopped = false;
    _item.removeWhere((item) => item.id.endsWith(herotag));
    _item.add(mediaItem);
    setMediaItem(mediaItem);
  }

  bool get _hasActiveSession =>
      _item.isNotEmpty ||
      _ohosSessionActive ||
      (!playbackState.isClosed && playbackState.value.processingState != .idle);

  void onVideoDetailDispose(String herotag) {
    if (!enableBackgroundPlay && !_hasActiveSession) return;

    final removed = _item.any((item) => item.id.endsWith(herotag));
    if (!removed && enableBackgroundPlay) return;

    _lastPos = null;
    _lastConfig = null;
    _lastPipActionState = null;
    if (removed) {
      _item.removeWhere((item) => item.id.endsWith(herotag));
    }
    if (!enableBackgroundPlay || _item.isEmpty) {
      clear();
      return;
    }
    final restored = _item.last;
    if (!_stopped && !playbackState.isClosed) {
      final paused = playbackState.value.copyWith(
        processingState: .ready,
        playing: false,
      );
      playbackState.add(paused);
      if (!mediaItem.isClosed) mediaItem.add(restored);
      if (PlatformUtils.isOhos && _ohosSessionActive) {
        final isLive = restored.isLive ?? false;
        _syncOhosAvSession(
          item: restored,
          state: AudioProcessingState.ready,
          playing: false,
          isLive: isLive,
          position: paused.position,
          speed: paused.speed,
          hasEpisodes: !isLive && _hasEpisodes,
        );
      }
    } else {
      setMediaItem(restored);
    }
  }

  void clearIfNeeded() {
    if (!enableBackgroundPlay && !_hasActiveSession) return;
    if (_item.isEmpty || !enableBackgroundPlay) clear();
  }

  void clear() {
    if (!enableBackgroundPlay && !_hasActiveSession) return;
    _stopped = false;
    _releaseOhosAvSession();
    if (!mediaItem.isClosed) mediaItem.add(null);
    _item.clear();
    _lastPos = null;
    _lastConfig = null;
    _lastPipActionState = null;
    /**
     * if (playbackState.processingState == AudioProcessingState.idle &&
            previousState?.processingState != AudioProcessingState.idle) {
          await AudioService._stop();
        }
     */
    if (!playbackState.isClosed) {
      if (playbackState.value.processingState == .idle) {
        playbackState.add(PlaybackState(processingState: .completed));
      }
      playbackState.add(PlaybackState(processingState: .idle));
    }
  }
}

const _refresh = MediaControl(
  androidIcon: 'drawable/ic_player_refresh',
  label: 'Refresh',
  action: .custom,
  customAction: CustomMediaAction(name: 'ACTION_REFRESH'),
);

const _dm = MediaControl(
  androidIcon: 'drawable/ic_state_danmaku',
  label: 'Danmaku',
  action: .custom,
  customAction: CustomMediaAction(name: 'ACTION_DM'),
);

const _play = MediaControl(
  androidIcon: 'drawable/ic_player_play',
  label: 'Play',
  action: .play,
);

const _pause = MediaControl(
  androidIcon: 'drawable/ic_player_pause',
  label: 'Pause',
  action: .pause,
);

const _rewind = MediaControl(
  androidIcon: 'drawable/ic_player_rewind_10s',
  label: 'Rewind',
  action: .rewind,
);

const _fastForward = MediaControl(
  androidIcon: 'drawable/ic_player_fast_forward_10s',
  label: 'Fast Forward',
  action: .fastForward,
);
