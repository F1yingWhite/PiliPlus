import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:ffi';
import 'dart:io' show File;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueNotifier, listEquals;

import 'package:media_kit/generated/libmpv/bindings.dart' as generated;
import 'package:media_kit/src/models/audio_device.dart';
import 'package:media_kit/src/models/audio_params.dart';
import 'package:media_kit/src/models/playable.dart';
import 'package:media_kit/src/models/player_log.dart';
import 'package:media_kit/src/models/player_state.dart';
import 'package:media_kit/src/models/player_stream.dart';
import 'package:media_kit/src/models/track.dart';
import 'package:media_kit/src/models/video_params.dart';
import 'package:media_kit/src/player/edl_parser.dart';
import 'package:media_kit/src/player/ohos_player_channel.dart';
import 'package:media_kit/src/player/player_configuration.dart';
import 'package:media_kit/src/player/subtitle_parser.dart';

/// Primary `Player` alias matching PiliPlus's `media-kit@native` fork where
/// `Player` and `NativePlayer` are mutually assignable.
typedef Player = NativePlayer;

/// Backwards-compatible alias for platform player references.
typedef PlatformPlayer = NativePlayer;

/// HarmonyOS `media_kit` player backed by native `libbilimpv.so` (+ AVPlayer
/// fallback) through `BiliPlayerPlugin.ets` (`com.piliplus.harmony/player`).
class NativePlayer {
  /// Reported libmpv client API version (2.3) for diagnostics/crash metadata.
  static int get apiVersion => (2 << 16) | 3;

  /// Direct-FFI compatibility facade for `MpvConvertWebp`.
  static const generated.MPV mpv = generated.MPV();

  /// Direct-FFI header helper used by `MpvConvertWebp`.
  static void setHeader(
    generated.MPV mpv,
    Pointer<generated.mpv_handle> ctx, {
    String? userAgent,
    String? referer,
    Map<String, String>? headers,
  }) {
    // No-op on HarmonyOS when `ctx == nullptr`; HTTP headers for playback are
    // passed natively through `BiliPlayerPlugin.open` via [setMediaHeader].
  }

  /// Creates and awaits initialization of a HarmonyOS native player session.
  static Future<NativePlayer> create({
    PlayerConfiguration configuration = const PlayerConfiguration(),
  }) async {
    final player = NativePlayer._(configuration: configuration);
    await player.ensureSessionReady();
    configuration.ready?.call();
    return player;
  }

  /// Synchronous constructor for callers that do not use [Player.create].
  factory NativePlayer({
    PlayerConfiguration configuration = const PlayerConfiguration(),
  }) {
    final player = NativePlayer._(configuration: configuration);
    player
        .ensureSessionReady()
        .then((_) {
          if (!player._disposed) {
            configuration.ready?.call();
          }
        })
        .catchError((Object _) {});
    return player;
  }

  NativePlayer._({required this.configuration}) {
    stream = PlayerStream(
      playlist: _playlistController.stream,
      playing: _playingController.stream,
      completed: _completedController.stream,
      position: _positionController.stream,
      duration: _durationController.stream,
      volume: _volumeController.stream,
      rate: _rateController.stream,
      pitch: _pitchController.stream,
      buffering: _bufferingController.stream,
      bufferingPercentage: _bufferingPercentageController.stream,
      buffer: _bufferController.stream,
      playlistMode: _playlistModeController.stream,
      shuffle: _shuffleController.stream,
      error: _errorController.stream,
      audioParams: _audioParamsController.stream,
      videoParams: _videoParamsController.stream,
      audioBitrate: _audioBitrateController.stream,
      audioDevice: _audioDeviceController.stream,
      audioDevices: _audioDevicesController.stream,
      track: _trackController.stream,
      tracks: _tracksController.stream,
      width: _widthController.stream,
      height: _heightController.stream,
      size: _sizeController.stream,
      subtitle: _subtitleController.stream,
      log: _logController.stream,
    );

    _properties.addAll(configuration.options);
    if (configuration.muted) {
      _state = _state.copyWith(volume: 0.0);
    } else if (configuration.options['volume'] != null) {
      final parsedVol = double.tryParse(configuration.options['volume']!);
      if (parsedVol != null && parsedVol.isFinite && parsedVol >= 0) {
        _state = _state.copyWith(volume: parsedVol);
      }
    }
    _properties['volume'] = _formatVolume(_state.volume);

    _initFuture = _initializeSession();
  }

  final PlayerConfiguration configuration;

  late final PlayerStream stream;
  PlayerState _state = const PlayerState();
  PlayerState get state => _state;

  /// Compatibility getter for callers accessing `player.platform`.
  PlatformPlayer? get platform => this;

  List<Media> _current = const <Media>[];

  /// Currently loaded media list (used by PiliPlus refresh and CDN failover).
  List<Media> get current => _current;

  final Map<String, String> _properties = <String, String>{};
  String? _userAgent;
  Map<String, String> _mediaHeaders = const <String, String>{};

  int? _sessionId;
  int? _textureId;
  int? get sessionId => _sessionId;
  int? get textureId => _textureId;

  final ValueNotifier<int?> textureIdNotifier = ValueNotifier<int?>(null);
  final ValueNotifier<ui.Rect?> videoRectNotifier = ValueNotifier<ui.Rect?>(
    null,
  );
  final ValueNotifier<int> videoRotationNotifier = ValueNotifier<int>(0);
  Completer<void> _firstFrameCompleter = Completer<void>();

  Future<void> get firstFrameFuture => _firstFrameCompleter.future;

  late final Future<void> _initFuture;
  StreamSubscription<Map<String, Object?>>? _eventSub;

  int _sourceVersion = 0;
  int _playStateGen = 0;
  int _seekRequestId = 0;
  int _pendingSeekRequestId = 0;
  DateTime? _pendingSeekAt;
  bool _disposed = false;
  int _replayingLoopVersion = -1;
  int _subtitleSeq = 0;
  List<String> _activeVideoBackups = const <String>[];
  List<String> _activeAudioBackups = const <String>[];
  Map<String, String>? _activeMediaHeaders;
  String? _activeCacheProfile;

  /// Whether [dispose] has been called on this player instance.
  bool get disposed => _disposed;

  bool _opened = false;
  bool _loaded = false;
  bool _firstFrameReceived = false;
  bool _bufferEmittedForSource = false;
  bool _hasVideoTrack = false;
  bool _hasAudioTrack = false;
  String _hwdec = 'libmpv';
  String _configuredHwdec = 'auto-safe';
  String _activeVideoUrl = '';
  String _activeAudioUrl = '';

  List<SubtitleCue> _subtitleCues = const <SubtitleCue>[];

  final _playlistController = StreamController<Playlist>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _completedController = StreamController<bool>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();
  final _volumeController = StreamController<double>.broadcast();
  final _rateController = StreamController<double>.broadcast();
  final _pitchController = StreamController<double>.broadcast();
  final _bufferingController = StreamController<bool>.broadcast();
  final _bufferingPercentageController = StreamController<double>.broadcast();
  final _bufferController = StreamController<Duration>.broadcast();
  final _playlistModeController = StreamController<PlaylistMode>.broadcast();
  final _shuffleController = StreamController<bool>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _audioParamsController = StreamController<AudioParams>.broadcast();
  final _videoParamsController = StreamController<VideoParams>.broadcast();
  final _audioBitrateController = StreamController<double?>.broadcast();
  final _audioDeviceController = StreamController<AudioDevice>.broadcast();
  final _audioDevicesController =
      StreamController<List<AudioDevice>>.broadcast();
  final _trackController = StreamController<Track>.broadcast();
  final _tracksController = StreamController<Tracks>.broadcast();
  final _widthController = StreamController<int>.broadcast();
  final _heightController = StreamController<int>.broadcast();
  final _sizeController = StreamController<(int, int)>.broadcast();
  final _subtitleController = StreamController<List<String>>.broadcast();
  final _logController = StreamController<PlayerLog>.broadcast();

  /// Awaits creation of the underlying `BiliPlayerPlugin` texture session.
  Future<void> ensureSessionReady() => _initFuture;

  Future<void> _initializeSession() async {
    final handle = await OhosPlayerChannel.create(diagnostics: false);
    if (handle == null) {
      return;
    }
    if (_disposed) {
      await OhosPlayerChannel.release(handle.sessionId);
      return;
    }

    final sid = handle.sessionId;
    try {
      // Apply initial channel configuration before publishing _sessionId so
      // callers waiting on _initFuture see a fully configured native session.
      if (_state.volume != 100.0) {
        await OhosPlayerChannel.setVolume(
          sid,
          (_state.volume / 100.0).clamp(0.0, 1.0),
        );
        if (_disposed) {
          await OhosPlayerChannel.release(sid);
          return;
        }
      }

      final initialRotate = int.tryParse(_properties['video-rotate'] ?? '');
      if (initialRotate != null && initialRotate != 0) {
        final normalizedRotate = ((initialRotate % 360) + 360) % 360;
        _properties['video-rotate'] = normalizedRotate.toString();
        videoRotationNotifier.value = normalizedRotate;
        final vp = _state.videoParams.copyWith(rotate: normalizedRotate);
        _state = _state.copyWith(videoParams: vp);
        _addSafe(_videoParamsController, vp);
        await OhosPlayerChannel.setVideoRotation(sid, normalizedRotate);
        if (_disposed) {
          await OhosPlayerChannel.release(sid);
          return;
        }
      }

      final initialVid =
          _properties['file-local-options/vid'] ?? _properties['vid'];
      if (initialVid != null && initialVid.isNotEmpty) {
        final audioOnly = initialVid == 'no';
        final nextVideoTrack = audioOnly
            ? VideoTrack.no()
            : (_state.tracks.video.length > 2
                  ? _state.tracks.video[2]
                  : VideoTrack.auto());
        if (_state.track.video != nextVideoTrack) {
          final nextTrack = _state.track.copyWith(video: nextVideoTrack);
          _state = _state.copyWith(track: nextTrack);
          _addSafe(_trackController, nextTrack);
        }
        await OhosPlayerChannel.setAudioOnly(sid, audioOnly);
        if (_disposed) {
          await OhosPlayerChannel.release(sid);
          return;
        }
      }

      final initialAf = _properties['af'];
      if (initialAf != null && initialAf.isNotEmpty) {
        await OhosPlayerChannel.setProperty(sid, 'af', initialAf);
        if (_disposed) {
          await OhosPlayerChannel.release(sid);
          return;
        }
      }
      final initialLavfi = _properties['lavfi-complex'];
      if (initialLavfi != null && initialLavfi.isNotEmpty) {
        await OhosPlayerChannel.setProperty(
          sid,
          'lavfi-complex',
          _stripOuterQuotes(initialLavfi),
        );
        if (_disposed) {
          await OhosPlayerChannel.release(sid);
          return;
        }
      }
      final initialHwdec = _properties['hwdec'];
      if (initialHwdec != null && initialHwdec.isNotEmpty) {
        _configuredHwdec = initialHwdec.trim().toLowerCase() == 'no'
            ? 'no'
            : 'auto-safe';
        _properties['hwdec'] = _configuredHwdec;
        await OhosPlayerChannel.setProperty(sid, 'hwdec', _configuredHwdec);
        if (_disposed) {
          await OhosPlayerChannel.release(sid);
          return;
        }
      }

      if (_disposed) {
        await OhosPlayerChannel.release(sid);
        return;
      }
      _sessionId = sid;
      _textureId = handle.textureId;
      _eventSub = OhosPlayerChannel.events.listen(_onNativeEvent);
      if (_disposed) {
        await _eventSub?.cancel();
        _eventSub = null;
        return;
      }
      textureIdNotifier.value = handle.textureId;
    } catch (_) {
      if (_sessionId == null) {
        await OhosPlayerChannel.release(sid);
      }
      rethrow;
    }
  }

  /// Sets default HTTP headers applied to subsequent [open] calls.
  ///
  /// Passing [headers] replaces previous custom headers so switching between
  /// App gRPC streams (no Referer) and Web streams (with Referer) works cleanly.
  void setMediaHeader({
    String? userAgent,
    String? referer,
    Map<String, String>? headers,
  }) {
    if (userAgent != null) {
      _userAgent = userAgent;
      _properties['user-agent'] = userAgent;
    }
    if (headers != null) {
      _mediaHeaders = Map<String, String>.from(headers);
    }
    if (referer != null) {
      if (referer.isEmpty) {
        _mediaHeaders = Map<String, String>.from(_mediaHeaders)
          ..remove('Referer')
          ..remove('referer');
      } else {
        _mediaHeaders = Map<String, String>.from(_mediaHeaders)
          ..['Referer'] = referer;
      }
      _properties['referrer'] = referer;
    }
  }

  /// Opens a [Media] or [Playlist] on the native `libbilimpv.so` session.
  Future<void> open(Playable playable, {bool play = true}) async {
    if (_disposed) return;
    await _initFuture;
    if (_disposed) return;

    final Playlist playlist;
    final Media target;
    if (playable is Media) {
      playlist = Playlist(<Media>[playable], index: 0);
      target = playable;
    } else if (playable is Playlist) {
      playlist = playable;
      if (playable.medias.isEmpty) {
        await stop();
        return;
      }
      final idx = playable.index.clamp(0, playable.medias.length - 1);
      target = playable.medias[idx];
    } else {
      return;
    }

    _current = List<Media>.unmodifiable(playlist.medias);
    final version = ++_sourceVersion;
    _playStateGen++;
    _opened = true;
    _loaded = false;
    _firstFrameReceived = false;
    _bufferEmittedForSource = false;
    _replayingLoopVersion = -1;
    if (_firstFrameCompleter.isCompleted) {
      _firstFrameCompleter = Completer<void>();
    }

    final extras = target.extras;
    final extraAudioFiles =
        extras?['audio-files']?.toString() ?? _properties['audio-files'] ?? '';
    final parsed = parseMediaUri(target.uri, externalAudioUrl: extraAudioFiles);
    _activeVideoUrl = parsed.videoUrl;
    _activeAudioUrl = parsed.audioUrl;

    // Reset mpv file-local video track option on every open() unless explicitly
    // requested for this media, so turning off "听视频" never stays stuck black.
    _properties.remove('file-local-options/vid');
    final explicitAudioOnly =
        extras?['vid']?.toString() == 'no' ||
        extras?['file-local-options/vid']?.toString() == 'no';
    _hasVideoTrack = !explicitAudioOnly;
    _hasAudioTrack = parsed.audioUrl.isNotEmpty || !parsed.isEdl;

    // Reset subtitle output when switching media; external subtitle tracks are
    // re-selected by PiliPlus via [setSubtitleTrack].
    _subtitleSeq++;
    _subtitleCues = const <SubtitleCue>[];

    // Normalize per-media rotation and clear stale rotation from prior media.
    final rotateRaw = extras?['video-rotate']?.toString();
    final parsedRotate = int.tryParse(rotateRaw ?? '') ?? 0;
    final targetRotate = ((parsedRotate % 360) + 360) % 360;
    final prevRotate = _state.videoParams.rotate ?? 0;
    final prevPropRotate = int.tryParse(_properties['video-rotate'] ?? '') ?? 0;
    final rotateChanged =
        targetRotate != prevRotate ||
        targetRotate != videoRotationNotifier.value ||
        targetRotate != prevPropRotate;
    _properties['video-rotate'] = targetRotate.toString();
    videoRotationNotifier.value = targetRotate;
    final nextVideoParams = _state.videoParams.copyWith(rotate: targetRotate);

    final startPos = target.start ?? Duration.zero;
    final prevPlaying = _state.playing;
    final prevDuration = _state.duration;
    final newTracks = _buildTracks(width: 0, height: 0);
    final newTrack = _buildActiveTrack(
      newTracks,
      subtitle: SubtitleTrack.no(),
      forceAudioOnly: explicitAudioOnly,
      resetAudio: true,
    );

    _pendingSeekRequestId = 0;
    _pendingSeekAt = null;
    _state = _state.copyWith(
      playlist: playlist,
      playing: play,
      completed: false,
      position: startPos,
      duration: Duration.zero,
      buffer: Duration.zero,
      buffering: true,
      width: 0,
      height: 0,
      videoParams: nextVideoParams,
      tracks: newTracks,
      track: newTrack,
      subtitle: const <String>['', ''],
    );
    videoRectNotifier.value = null;

    _addSafe(_sizeController, const (0, 0));
    _addSafe(_playlistController, playlist);
    if (play != prevPlaying) {
      _addSafe(_playingController, play);
    }
    if (prevDuration != Duration.zero) {
      _addSafe(_durationController, Duration.zero);
    }
    if (rotateChanged) {
      _addSafe(_videoParamsController, nextVideoParams);
    }
    _addSafe(_completedController, false);
    _addSafe(_bufferingController, true);
    _addSafe(_positionController, startPos);
    _addSafe(_tracksController, newTracks);
    _addSafe(_trackController, newTrack);
    _addSafe(_subtitleController, const <String>['', '']);

    final sid = _sessionId;
    if (sid == null) {
      final wasPlaying = _state.playing;
      final wasBuffering = _state.buffering;
      _state = _state.copyWith(playing: false, buffering: false);
      if (wasPlaying) {
        _addSafe(_playingController, false);
      }
      if (wasBuffering) {
        _addSafe(_bufferingController, false);
      }
      if (!_firstFrameCompleter.isCompleted) {
        _firstFrameCompleter.complete();
      }
      _addSafe(
        _errorController,
        'Failed to initialize native HarmonyOS player session',
      );
      return;
    }

    _activeMediaHeaders = target.httpHeaders == null
        ? null
        : Map<String, String>.unmodifiable(target.httpHeaders!);
    final mergedHeaders = _buildEffectiveHeaders(_activeMediaHeaders);
    final proxy =
        extras?['http-proxy']?.toString() ?? _properties['http-proxy'] ?? '';
    final videoBackups = _parseBackupList(extras?['bili-video-backups']);
    final audioBackups = _parseBackupList(extras?['bili-audio-backups']);
    _activeVideoBackups = videoBackups;
    _activeAudioBackups = audioBackups;

    final rawLavfi = extras?['lavfi-complex']?.toString() ?? '';
    final normalizedLavfi = _stripOuterQuotes(rawLavfi);
    _properties['lavfi-complex'] = normalizedLavfi;

    final hintWidth = _parsePositiveInt(extras?['bili-hint-width']);
    final hintHeight = _parsePositiveInt(extras?['bili-hint-height']);
    final cacheProfile = _resolveCacheProfile(parsed.videoUrl, extras);
    _activeCacheProfile = cacheProfile;
    final exactStartRaw = extras?['bili-exact-start'];
    final exactStart =
        exactStartRaw == true || exactStartRaw?.toString() == '1';

    await OhosPlayerChannel.open(
      sessionId: sid,
      videoUrl: parsed.videoUrl,
      audioUrl: parsed.audioUrl,
      videoBackups: videoBackups,
      audioBackups: audioBackups,
      headers: mergedHeaders,
      proxy: proxy,
      startSeconds: startPos.inMilliseconds / 1000.0,
      sourceVersion: version,
      autoPlay: play,
      audioOnly: explicitAudioOnly,
      lavfiComplex: normalizedLavfi,
      videoRotation: targetRotate,
      hintWidth: hintWidth,
      hintHeight: hintHeight,
      cacheProfile: cacheProfile,
      exactStart: exactStart,
    );
  }

  /// Preloads [media] into the native HarmonyOS preloader slot so a subsequent
  /// [open] call with matching URLs can adopt the warmed native player.
  Future<bool> preload(Media media) async {
    if (_disposed) return false;
    await _initFuture;
    if (_disposed) return false;

    final extras = media.extras;
    final extraAudioFiles =
        extras?['audio-files']?.toString() ?? _properties['audio-files'] ?? '';
    final parsed = parseMediaUri(media.uri, externalAudioUrl: extraAudioFiles);
    if (parsed.videoUrl.isEmpty) return false;

    final mergedHeaders = _buildEffectiveHeaders(media.httpHeaders);
    final proxy =
        extras?['http-proxy']?.toString() ?? _properties['http-proxy'] ?? '';
    final videoBackups = _parseBackupList(extras?['bili-video-backups']);
    final audioBackups = _parseBackupList(extras?['bili-audio-backups']);
    final cacheProfile = _resolveCacheProfile(parsed.videoUrl, extras);
    final exactStartRaw = extras?['bili-exact-start'];
    final exactStart =
        exactStartRaw == true || exactStartRaw?.toString() == '1';
    final startPos = media.start ?? Duration.zero;
    final startSeconds = startPos > Duration.zero
        ? startPos.inMilliseconds / 1000.0
        : 0.0;

    return OhosPlayerChannel.preloadMedia(
      videoUrl: parsed.videoUrl,
      audioUrl: parsed.audioUrl.isEmpty ? null : parsed.audioUrl,
      videoBackups: videoBackups.isEmpty ? null : videoBackups,
      audioBackups: audioBackups.isEmpty ? null : audioBackups,
      headers: mergedHeaders.isEmpty ? null : mergedHeaders,
      proxy: proxy.isEmpty ? null : proxy,
      startSeconds: startSeconds,
      cacheProfile: cacheProfile,
      exactStart: exactStart,
      hwdec: _configuredHwdec,
    );
  }

  /// Cancels any active native HarmonyOS preloaded media instance.
  Future<void> cancelPreload() async {
    if (_disposed) return;
    await OhosPlayerChannel.cancelPreload();
  }

  static int? _parsePositiveInt(Object? raw) {
    if (raw is int) return raw > 0 ? raw : null;
    if (raw is num) {
      final value = raw.toInt();
      return value > 0 ? value : null;
    }
    if (raw is String) {
      final value = int.tryParse(raw.trim());
      return (value != null && value > 0) ? value : null;
    }
    return null;
  }

  static String _resolveCacheProfile(
    String videoUrl,
    Map<String, Object?>? extras,
  ) {
    final cacheOpt = extras?['cache']?.toString().trim().toLowerCase();
    final trimmed = videoUrl.trim();
    final isLocalUrl =
        trimmed.startsWith('file://') ||
        trimmed.startsWith('/') ||
        (trimmed.length >= 2 && trimmed[1] == ':');
    if (cacheOpt == 'no' || isLocalUrl) {
      return 'local';
    }
    final isLiveFlag = extras?['bili-is-live']?.toString();
    final maxBackBytes = extras?['demuxer-max-back-bytes']?.toString();
    if (isLiveFlag == '1' || isLiveFlag == 'true' || maxBackBytes == '0') {
      return 'live';
    }
    return 'vod';
  }

  static List<String> _parseBackupList(Object? raw) {
    if (raw is List) {
      return raw
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    if (raw is String && raw.isNotEmpty) {
      return raw
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    return const <String>[];
  }

  /// Starts or resumes playback.
  Future<void> play() async {
    if (_disposed) return;
    await _initFuture;
    if (_disposed) return;
    final sid = _sessionId;
    if (sid == null) return;

    final version = _sourceVersion;
    final gen = ++_playStateGen;
    // If replaying from EOF (e.g. single-cycle audio mode), rewind first.
    if (_state.completed) {
      await seek(Duration.zero);
      if (_disposed || version != _sourceVersion || gen != _playStateGen) {
        return;
      }
    }

    await OhosPlayerChannel.play(sid);
    if (!_disposed &&
        gen == _playStateGen &&
        version == _sourceVersion &&
        (!_state.playing || _state.completed)) {
      _state = _state.copyWith(playing: true, completed: false);
      _addSafe(_completedController, false);
      _addSafe(_playingController, true);
    }
  }

  /// Pauses playback.
  Future<void> pause() async {
    if (_disposed) return;
    await _initFuture;
    if (_disposed) return;
    final sid = _sessionId;
    if (sid == null) return;

    final version = _sourceVersion;
    final gen = ++_playStateGen;
    await OhosPlayerChannel.pause(sid);
    if (!_disposed &&
        gen == _playStateGen &&
        version == _sourceVersion &&
        _state.playing) {
      _state = _state.copyWith(playing: false);
      _addSafe(_playingController, false);
    }
  }

  /// Toggles between playing and paused states.
  Future<void> playOrPause() async {
    if (_state.playing) {
      await pause();
    } else {
      await play();
    }
  }

  /// Stops playback and resets position/dimensions.
  Future<void> stop() async {
    if (_disposed) return;
    await _initFuture;
    if (_disposed) return;
    _sourceVersion++;
    _playStateGen++;
    _subtitleSeq++;
    _opened = false;
    _loaded = false;
    _firstFrameReceived = false;
    _replayingLoopVersion = -1;
    _activeVideoUrl = '';
    _activeAudioUrl = '';
    _activeVideoBackups = const <String>[];
    _activeAudioBackups = const <String>[];
    _activeMediaHeaders = null;
    _activeCacheProfile = null;
    _pendingSeekRequestId = 0;
    _pendingSeekAt = null;
    if (!_firstFrameCompleter.isCompleted) {
      _firstFrameCompleter.complete();
    }
    final sid = _sessionId;
    if (sid != null) {
      await OhosPlayerChannel.stop(sid);
    }
    if (_disposed || _opened) return;
    _current = const <Media>[];
    _subtitleCues = const <SubtitleCue>[];
    videoRectNotifier.value = null;
    final clearedTrack = _state.track.copyWith(subtitle: SubtitleTrack.no());
    _state = _state.copyWith(
      playlist: const Playlist(<Media>[]),
      playing: false,
      completed: false,
      buffering: false,
      position: Duration.zero,
      duration: Duration.zero,
      buffer: Duration.zero,
      width: 0,
      height: 0,
      track: clearedTrack,
      subtitle: const <String>['', ''],
    );
    _addSafe(_sizeController, const (0, 0));
    _addSafe(_playingController, false);
    _addSafe(_bufferingController, false);
    _addSafe(_positionController, Duration.zero);
    _addSafe(_durationController, Duration.zero);
    _addSafe(_trackController, clearedTrack);
    _addSafe(_subtitleController, const <String>['', '']);
  }

  /// Seeks to [duration].
  Future<void> seek(Duration duration, {bool precise = true}) async {
    if (_disposed) return;
    await _initFuture;
    if (_disposed) return;
    final sid = _sessionId;
    if (sid == null) return;

    final clamped = duration < Duration.zero ? Duration.zero : duration;
    final wasCompleted = _state.completed;
    _seekRequestId++;
    _pendingSeekRequestId = _seekRequestId;
    _pendingSeekAt = DateTime.now();
    _state = _state.copyWith(position: clamped, completed: false);
    if (wasCompleted) {
      _addSafe(_completedController, false);
    }
    _addSafe(_positionController, clamped);
    _updateSubtitleForPosition(clamped);

    await OhosPlayerChannel.seek(
      sid,
      clamped.inMilliseconds / 1000.0,
      requestId: _seekRequestId,
      precise: precise,
    );
  }

  /// Sets playback speed multiplier (0.25 .. 4.0).
  Future<void> setRate(double rate) async {
    if (_disposed || !rate.isFinite) return;
    await _initFuture;
    if (_disposed) return;
    final safeRate = rate.clamp(0.25, 4.0).toDouble();
    _state = _state.copyWith(rate: safeRate);
    _properties['speed'] = safeRate.toString();
    _addSafe(_rateController, safeRate);
    final sid = _sessionId;
    if (sid != null) {
      await OhosPlayerChannel.setRate(sid, safeRate);
    }
  }

  /// Sets volume on mpv's `0.0 .. 100.0` scale (mapped to `0.0 .. 1.0` natively).
  Future<void> setVolume(double volume) async {
    if (_disposed || !volume.isFinite) return;
    await _initFuture;
    if (_disposed) return;
    final safeVol = volume < 0.0 ? 0.0 : volume;
    _state = _state.copyWith(volume: safeVol);
    _properties['volume'] = _formatVolume(safeVol);
    _addSafe(_volumeController, safeVol);
    final sid = _sessionId;
    if (sid != null) {
      await OhosPlayerChannel.setVolume(sid, (safeVol / 100.0).clamp(0.0, 1.0));
    }
  }

  /// Sets audio pitch multiplier (tracked in state).
  Future<void> setPitch(double pitch) async {
    if (_disposed) return;
    _state = _state.copyWith(pitch: pitch);
    _addSafe(_pitchController, pitch);
  }

  /// Sets playlist repeat mode.
  Future<void> setPlaylistMode(PlaylistMode playlistMode) async {
    if (_disposed) return;
    _state = _state.copyWith(playlistMode: playlistMode);
    _addSafe(_playlistModeController, playlistMode);
  }

  /// Sets playlist shuffle mode.
  Future<void> setShuffle(bool shuffle) async {
    if (_disposed) return;
    _state = _state.copyWith(shuffle: shuffle);
    _addSafe(_shuffleController, shuffle);
  }

  /// Selects a video track (`VideoTrack.no()` enables native audio-only mode).
  Future<void> setVideoTrack(VideoTrack track) async {
    if (_disposed) return;
    await _initFuture;
    if (_disposed) return;

    final audioOnly = track.id == 'no';
    final sid = _sessionId;
    if (sid != null) {
      await OhosPlayerChannel.setAudioOnly(sid, audioOnly);
    }
    final nextTrack = _state.track.copyWith(video: track);
    _state = _state.copyWith(track: nextTrack);
    _addSafe(_trackController, nextTrack);
  }

  /// Selects an audio track. External URI tracks re-open with the new audio URL.
  Future<void> setAudioTrack(AudioTrack track) async {
    if (_disposed) return;
    await _initFuture;
    if (_disposed) return;

    final nextTrack = _state.track.copyWith(audio: track);
    _state = _state.copyWith(track: nextTrack);
    _addSafe(_trackController, nextTrack);

    if (track.uri && track.id.isNotEmpty) {
      if (track.id != _activeAudioUrl) {
        _activeAudioBackups = const <String>[];
      }
      _properties['audio-files'] = track.id;
      _activeAudioUrl = track.id;
      final sid = _sessionId;
      if (_opened && sid != null && _activeVideoUrl.isNotEmpty) {
        final version = ++_sourceVersion;
        _loaded = false;
        _firstFrameReceived = false;
        _bufferEmittedForSource = false;
        _replayingLoopVersion = -1;
        _pendingSeekRequestId = 0;
        _pendingSeekAt = null;
        if (_firstFrameCompleter.isCompleted) {
          _firstFrameCompleter = Completer<void>();
        }
        final audioOnly = _state.track.video.id == 'no';
        final lavfiComplex = _stripOuterQuotes(
          _properties['lavfi-complex'] ?? '',
        );
        final videoRotation = ((videoRotationNotifier.value % 360) + 360) % 360;
        final cacheProfile =
            _activeCacheProfile ?? _resolveCacheProfile(_activeVideoUrl, null);
        await OhosPlayerChannel.open(
          sessionId: sid,
          videoUrl: _activeVideoUrl,
          audioUrl: track.id,
          videoBackups: _activeVideoBackups,
          audioBackups: _activeAudioBackups,
          headers: _buildEffectiveHeaders(_activeMediaHeaders),
          proxy: _properties['http-proxy'] ?? '',
          startSeconds: _state.position.inMilliseconds / 1000.0,
          sourceVersion: version,
          autoPlay: _state.playing,
          audioOnly: audioOnly,
          lavfiComplex: lavfiComplex,
          videoRotation: videoRotation,
          cacheProfile: cacheProfile,
          exactStart: true,
        );
      }
    }
  }

  /// Selects or loads an external subtitle track (`SubtitleTrack.no()`,
  /// `memory://<WebVTT>`, or a local `.vtt`/`.srt` file path).
  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    if (_disposed) return;
    final seq = ++_subtitleSeq;

    final nextTrack = _state.track.copyWith(subtitle: track);
    _state = _state.copyWith(track: nextTrack);
    _addSafe(_trackController, nextTrack);

    if (track.id == 'no' || (track.id == 'auto' && !track.uri && !track.data)) {
      _subtitleCues = const <SubtitleCue>[];
      _emitSubtitle(const <String>['', '']);
      return;
    }

    String? rawContent;
    if (track.id.startsWith('memory://')) {
      rawContent = track.id.substring('memory://'.length);
    } else if (track.data) {
      rawContent = track.id;
    } else if (track.uri) {
      final parsedUri = Uri.tryParse(track.id);
      String path;
      if (parsedUri != null && parsedUri.scheme == 'file') {
        try {
          path = parsedUri.host.isEmpty
              ? parsedUri.toFilePath()
              : Uri.decodeComponent(parsedUri.path);
        } catch (_) {
          path = parsedUri.path;
        }
      } else {
        path = track.id;
      }
      if (!path.startsWith('http://') && !path.startsWith('https://')) {
        try {
          final bytes = await File(path).readAsBytes();
          if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
            final unitCount = (bytes.length - 2) ~/ 2;
            final codeUnits = List<int>.generate(
              unitCount,
              (i) => bytes[2 + i * 2] | (bytes[3 + i * 2] << 8),
              growable: false,
            );
            rawContent = String.fromCharCodes(codeUnits);
          } else if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
            final unitCount = (bytes.length - 2) ~/ 2;
            final codeUnits = List<int>.generate(
              unitCount,
              (i) => (bytes[2 + i * 2] << 8) | bytes[3 + i * 2],
              growable: false,
            );
            rawContent = String.fromCharCodes(codeUnits);
          } else {
            rawContent = utf8.decode(bytes, allowMalformed: true);
          }
        } catch (_) {
          rawContent = null;
        }
      }
    }

    if (_disposed || seq != _subtitleSeq) return;
    if (rawContent != null && rawContent.isNotEmpty) {
      _subtitleCues = SubtitleParser.parse(rawContent);
      _updateSubtitleForPosition(_state.position);
    } else {
      _subtitleCues = const <SubtitleCue>[];
      _emitSubtitle(const <String>['', '']);
    }
  }

  /// Selects an audio output device (tracked in state on HarmonyOS).
  Future<void> setAudioDevice(AudioDevice audioDevice) async {
    if (_disposed) return;
    _state = _state.copyWith(audioDevice: audioDevice);
    _addSafe(_audioDeviceController, audioDevice);
  }

  /// Sets an mpv property, forwarding supported controls to `BiliPlayerPlugin.ets`.
  Future<void> setProperty(String name, String value) async {
    if (_disposed) return;
    _properties[name] = value;

    switch (name) {
      case 'volume':
        final v = double.tryParse(value);
        if (v != null && v.isFinite) {
          await setVolume(v);
        }
      case 'speed':
        final r = double.tryParse(value);
        if (r != null && r.isFinite) {
          await setRate(r);
        }
      case 'video-rotate':
        final deg = int.tryParse(value) ?? 0;
        final normalized = ((deg % 360) + 360) % 360;
        final normalizedStr = normalized.toString();
        _properties['video-rotate'] = normalizedStr;
        videoRotationNotifier.value = normalized;
        final vp = _state.videoParams.copyWith(rotate: normalized);
        _state = _state.copyWith(videoParams: vp);
        _addSafe(_videoParamsController, vp);
        await _initFuture;
        if (_disposed || _properties['video-rotate'] != normalizedStr) return;
        final sid = _sessionId;
        if (sid != null) {
          await OhosPlayerChannel.setVideoRotation(sid, normalized);
        }
      case 'vid':
      case 'file-local-options/vid':
        final audioOnly = value == 'no';
        final nextVideoTrack = audioOnly
            ? VideoTrack.no()
            : (_state.tracks.video.length > 2
                  ? _state.tracks.video[2]
                  : VideoTrack.auto());
        if (_state.track.video != nextVideoTrack) {
          final nextTrack = _state.track.copyWith(video: nextVideoTrack);
          _state = _state.copyWith(track: nextTrack);
          _addSafe(_trackController, nextTrack);
        }
        await _initFuture;
        if (_disposed || _properties[name] != value) return;
        final sid = _sessionId;
        if (sid != null) {
          await OhosPlayerChannel.setAudioOnly(sid, audioOnly);
        }
      case 'user-agent':
        _userAgent = value;
      case 'referrer':
        setMediaHeader(referer: value);
      case 'af':
        await _initFuture;
        if (_disposed || _properties['af'] != value) return;
        final sid = _sessionId;
        if (sid != null) {
          await OhosPlayerChannel.setProperty(sid, 'af', value);
        }
      case 'lavfi-complex':
        final normalized = _stripOuterQuotes(value);
        _properties['lavfi-complex'] = normalized;
        await _initFuture;
        if (_disposed || _properties['lavfi-complex'] != normalized) return;
        final sid = _sessionId;
        if (sid != null) {
          await OhosPlayerChannel.setProperty(sid, 'lavfi-complex', normalized);
        }
      case 'hwdec':
        final normalized = value.trim().toLowerCase() == 'no'
            ? 'no'
            : 'auto-safe';
        _properties['hwdec'] = normalized;
        if (normalized == _configuredHwdec && _sessionId != null) {
          return;
        }
        _configuredHwdec = normalized;
        await _initFuture;
        if (_disposed || _properties['hwdec'] != normalized) return;
        final sid = _sessionId;
        if (sid != null) {
          await OhosPlayerChannel.setProperty(sid, 'hwdec', normalized);
        }
      default:
        break;
    }
  }

  static String _stripOuterQuotes(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length >= 2 &&
        trimmed.startsWith('"') &&
        trimmed.endsWith('"')) {
      return trimmed.substring(1, trimmed.length - 1);
    }
    return trimmed;
  }

  /// Synchronously reads an mpv property string (matches PiliPlus's native fork).
  String getProperty(String name) {
    switch (name) {
      case 'volume':
        return _formatVolume(_state.volume);
      case 'hwdec-current':
        return _hwdec.isNotEmpty ? _hwdec : 'no';
      case 'speed':
        return _state.rate.toString();
      case 'video-rotate':
        return (_state.videoParams.rotate ?? 0).toString();
      case 'pause':
        return _state.playing ? 'no' : 'yes';
      default:
        return _properties[name] ?? '';
    }
  }

  /// Executes an mpv command list (e.g. `change-list glsl-shaders ...`).
  Future<void> command(List<String> args) async {
    if (_disposed || args.isEmpty) return;
    final cmd = args.first;
    if (cmd == 'change-list' && args.length >= 4 && args[1] == 'glsl-shaders') {
      if (args[2] == 'clr') {
        _properties['glsl-shaders'] = '';
      } else {
        _properties['glsl-shaders'] = args[3];
      }
    }
  }

  /// Updates the native surface texture buffer dimensions.
  Future<void> resize(int width, int height) async {
    if (_disposed || width <= 0 || height <= 0) return;
    await _initFuture;
    if (_disposed) return;
    final sid = _sessionId;
    if (sid != null) {
      await OhosPlayerChannel.resize(sid, width, height);
    }
  }

  /// Captures the current video surface frame as a real [ui.Image].
  ///
  /// Matches PiliPlus's `media-kit@native` fork return type (`Future<ui.Image?>`).
  Future<ui.Image?> screenshot({
    String? format = 'image/jpeg',
    bool includeLibassSubtitles = false,
  }) async {
    if (_disposed) return null;
    await _initFuture;
    if (_disposed) return null;
    final sid = _sessionId;
    if (sid == null) return null;

    final bytes = await OhosPlayerChannel.captureFrame(sid);
    if (bytes == null || bytes.isEmpty) return null;

    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null;
    } finally {
      codec?.dispose();
    }
  }

  /// Releases the native `libbilimpv.so` session and closes all streams.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (!_firstFrameCompleter.isCompleted) {
      _firstFrameCompleter.complete();
    }

    await _eventSub?.cancel();
    _eventSub = null;

    // Wait for any in-flight native create() to finish so release is serialized.
    try {
      await _initFuture;
    } catch (_) {}

    await _eventSub?.cancel();
    _eventSub = null;

    final sid = _sessionId;
    _sessionId = null;
    _textureId = null;
    textureIdNotifier.value = null;
    videoRectNotifier.value = null;

    if (sid != null) {
      await OhosPlayerChannel.release(sid);
    }

    // Do not call .dispose() on ValueNotifiers here: parent State.dispose()
    // can run while child SimpleVideo/Video widgets are still unmounting or
    // animating out. Let GC reclaim them once listeners detach.

    await Future.wait<void>(<Future<void>>[
      _playlistController.close(),
      _playingController.close(),
      _completedController.close(),
      _positionController.close(),
      _durationController.close(),
      _volumeController.close(),
      _rateController.close(),
      _pitchController.close(),
      _bufferingController.close(),
      _bufferingPercentageController.close(),
      _bufferController.close(),
      _playlistModeController.close(),
      _shuffleController.close(),
      _errorController.close(),
      _audioParamsController.close(),
      _videoParamsController.close(),
      _audioBitrateController.close(),
      _audioDeviceController.close(),
      _audioDevicesController.close(),
      _trackController.close(),
      _tracksController.close(),
      _widthController.close(),
      _heightController.close(),
      _sizeController.close(),
      _subtitleController.close(),
      _logController.close(),
    ]);
  }

  static int? _safeToInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num && raw.isFinite) return raw.toInt();
    return null;
  }

  static Duration _secondsToDuration(double seconds) {
    if (!seconds.isFinite || seconds <= 0) return Duration.zero;
    final ms = seconds * 1000.0;
    if (!ms.isFinite) return const Duration(milliseconds: 1 << 50);
    return Duration(milliseconds: ms.round().clamp(0, 1 << 50));
  }

  void _onNativeEvent(Map<String, Object?> payload) {
    if (_disposed || !_opened) return;
    final sid = _safeToInt(payload['sessionId']);
    if (sid == null || sid != _sessionId) return;

    final sourceVersion = _safeToInt(payload['sourceVersion']) ?? 0;
    if (sourceVersion > 0 && sourceVersion < _sourceVersion) {
      return;
    }

    final type = payload['type']?.toString();
    if (type == 'state') {
      _handleStatePayload(payload);
    } else if (type == 'event') {
      _handleDiscretePayload(payload);
    }
  }

  void _handleStatePayload(Map<String, Object?> payload) {
    final posSec = (payload['position'] as num?)?.toDouble() ?? 0.0;
    final durSec = (payload['duration'] as num?)?.toDouble() ?? 0.0;
    final bufSec = (payload['bufferedSeconds'] as num?)?.toDouble() ?? posSec;
    final width = _safeToInt(payload['width']) ?? 0;
    final height = _safeToInt(payload['height']) ?? 0;
    final rotation = _safeToInt(payload['videoRotation']) ?? 0;
    final paused = payload['paused'] == true;
    final buffering = payload['buffering'] == true;
    final eof = payload['eof'] == true;
    final loaded = payload['loaded'] == true;
    final rawSpeed = (payload['speed'] as num?)?.toDouble();
    final speed = (rawSpeed != null && rawSpeed.isFinite)
        ? rawSpeed
        : _state.rate;
    final hwdec = payload['hwdec']?.toString() ?? '';
    final rawVideoFps = (payload['videoFps'] as num?)?.toDouble();
    final videoFps = (rawVideoFps != null && rawVideoFps.isFinite)
        ? rawVideoFps
        : 0.0;

    if (hwdec.isNotEmpty) {
      _hwdec = hwdec;
    }
    if (loaded) {
      _loaded = true;
    }

    final pos = posSec.isFinite
        ? _secondsToDuration(posSec)
        : _state.position;
    final dur = durSec.isFinite
        ? _secondsToDuration(durSec)
        : Duration.zero;
    final buf = bufSec.isFinite
        ? _secondsToDuration(bufSec)
        : _state.buffer;

    final prev = _state;
    var next = prev;

    final sizeChanged =
        width > 0 &&
        height > 0 &&
        (width != prev.width || height != prev.height);
    final rotationChanged = rotation != (prev.videoParams.rotate ?? 0);
    if (sizeChanged) {
      _hasVideoTrack = true;
      final videoParams = prev.videoParams.copyWith(
        w: width,
        h: height,
        dw: width,
        dh: height,
        aspect: height > 0 ? width / height : null,
        rotate: rotation,
      );
      final tracks = _buildTracks(width: width, height: height, fps: videoFps);
      final track = _buildActiveTrack(tracks);
      next = next.copyWith(
        width: width,
        height: height,
        videoParams: videoParams,
        tracks: tracks,
        track: track,
      );
    } else if (rotationChanged) {
      final videoParams = prev.videoParams.copyWith(rotate: rotation);
      next = next.copyWith(videoParams: videoParams);
    }

    final seekInFlight =
        _pendingSeekRequestId > 0 &&
        _pendingSeekAt != null &&
        DateTime.now().difference(_pendingSeekAt!).inMilliseconds < 2500;
    if (_pendingSeekRequestId > 0 && !seekInFlight) {
      _pendingSeekRequestId = 0;
      _pendingSeekAt = null;
    }

    final effectivePos = seekInFlight ? prev.position : pos;
    final effectiveEof = seekInFlight ? false : eof;
    final effectivePlaying = _opened && !paused && !effectiveEof;

    final posChanged = effectivePos != prev.position;
    final durChanged = dur > Duration.zero && dur != prev.duration;
    final bufChanged = buf != prev.buffer || !_bufferEmittedForSource;
    final playingChanged = effectivePlaying != prev.playing;
    final bufferingChanged = buffering != prev.buffering;
    final completedChanged = effectiveEof != prev.completed;
    final rateChanged = speed > 0 && (speed - prev.rate).abs() > 0.001;

    next = next.copyWith(
      position: effectivePos,
      duration: dur > Duration.zero ? dur : prev.duration,
      buffer: buf,
      playing: effectivePlaying,
      buffering: buffering,
      completed: effectiveEof,
      rate: speed > 0 ? speed : prev.rate,
    );
    _state = next;

    if (sizeChanged) {
      if (_firstFrameReceived) {
        videoRectNotifier.value = ui.Rect.fromLTWH(
          0,
          0,
          width.toDouble(),
          height.toDouble(),
        );
        _addSafe(_sizeController, (width, height));
      }
      _addSafe(_widthController, width);
      _addSafe(_heightController, height);
      _addSafe(_videoParamsController, next.videoParams);
      _addSafe(_tracksController, next.tracks);
      _addSafe(_trackController, next.track);
    } else if (rotationChanged) {
      _addSafe(_videoParamsController, next.videoParams);
    }
    if (rotation != videoRotationNotifier.value) {
      videoRotationNotifier.value = rotation;
    }
    if (durChanged) {
      _addSafe(_durationController, next.duration);
    }
    if (bufChanged) {
      _bufferEmittedForSource = true;
      _addSafe(_bufferController, buf);
    }
    if (posChanged) {
      _addSafe(_positionController, effectivePos);
      _updateSubtitleForPosition(effectivePos);
    }
    if (bufferingChanged) {
      _addSafe(_bufferingController, buffering);
    }
    if (rateChanged) {
      _addSafe(_rateController, next.rate);
    }
    if (playingChanged) {
      _playStateGen++;
      _addSafe(_playingController, effectivePlaying);
    }
    if (completedChanged) {
      _addSafe(_completedController, effectiveEof);
      if (effectiveEof && _state.playlistMode == PlaylistMode.single) {
        _triggerSingleLoopReplay();
      }
    }
  }

  void _triggerSingleLoopReplay() {
    if (_disposed || !_opened || _replayingLoopVersion == _sourceVersion) {
      return;
    }
    final version = _sourceVersion;
    _replayingLoopVersion = version;
    seek(Duration.zero).then((_) {
      if (!_disposed && _opened && version == _sourceVersion) {
        return play();
      }
    }).catchError((Object _) {}).whenComplete(() {
      if (_replayingLoopVersion == version) {
        _replayingLoopVersion = -1;
      }
    });
  }

  void _handleDiscretePayload(Map<String, Object?> payload) {
    final kind = payload['kind']?.toString() ?? '';
    switch (kind) {
      case 'ready':
        _loaded = true;
        final durSec = (payload['duration'] as num?)?.toDouble() ?? 0.0;
        if (durSec.isFinite && durSec > 0) {
          final dur = _secondsToDuration(durSec);
          if (dur != _state.duration) {
            _state = _state.copyWith(duration: dur);
            _addSafe(_durationController, dur);
          }
        }
        if (!_bufferEmittedForSource) {
          _bufferEmittedForSource = true;
          _addSafe(_bufferController, _state.buffer);
        }
      case 'firstFrame':
        _firstFrameReceived = true;
        final wasBuffering = _state.buffering;
        if (!_firstFrameCompleter.isCompleted) {
          _firstFrameCompleter.complete();
        }
        final width = _safeToInt(payload['width']) ?? _state.width;
        final height = _safeToInt(payload['height']) ?? _state.height;
        if (width > 0 && height > 0) {
          if (width != _state.width || height != _state.height) {
            _hasVideoTrack = true;
            final videoParams = _state.videoParams.copyWith(
              w: width,
              h: height,
              dw: width,
              dh: height,
              aspect: height > 0 ? width / height : null,
              rotate: videoRotationNotifier.value,
            );
            final tracks = _buildTracks(width: width, height: height);
            final track = _buildActiveTrack(tracks);
            _state = _state.copyWith(
              width: width,
              height: height,
              videoParams: videoParams,
              tracks: tracks,
              track: track,
            );
            _addSafe(_widthController, width);
            _addSafe(_heightController, height);
            _addSafe(_videoParamsController, videoParams);
            _addSafe(_tracksController, tracks);
            _addSafe(_trackController, track);
          }
          videoRectNotifier.value = ui.Rect.fromLTWH(
            0,
            0,
            width.toDouble(),
            height.toDouble(),
          );
          _addSafe(_sizeController, (width, height));
        }
        if (wasBuffering) {
          _state = _state.copyWith(buffering: false);
          _addSafe(_bufferingController, false);
        }
      case 'seekDone':
        final reqId = _safeToInt(payload['requestId']) ?? 0;
        if (_pendingSeekRequestId > 0 && reqId < _pendingSeekRequestId) {
          break;
        }
        if (reqId == 0 || reqId >= _pendingSeekRequestId) {
          _pendingSeekRequestId = 0;
          _pendingSeekAt = null;
        }
        final posSec = (payload['position'] as num?)?.toDouble() ?? -1.0;
        if (posSec.isFinite && posSec >= 0) {
          final pos = _secondsToDuration(posSec);
          _state = _state.copyWith(position: pos);
          _addSafe(_positionController, pos);
          _updateSubtitleForPosition(pos);
        }
      case 'eof':
        final wasPlaying = _state.playing;
        final wasCompleted = _state.completed;
        _state = _state.copyWith(playing: false, completed: true);
        if (wasPlaying) {
          _playStateGen++;
          _addSafe(_playingController, false);
        }
        if (!wasCompleted) {
          _addSafe(_completedController, true);
        }
        if (_state.playlistMode == PlaylistMode.single) {
          _triggerSingleLoopReplay();
        }
      case 'error':
        final code = _safeToInt(payload['errorCode']) ?? -1;
        final rawMsg = payload['errorMessage']?.toString() ?? 'Playback error';
        final isAudioError = rawMsg.contains('音轨');
        final isFatalError = !isAudioError || payload['loaded'] != true;
        final isHttpVideo =
            _activeVideoUrl.startsWith('https://') ||
            _activeVideoUrl.startsWith('http://');
        final isHttpAudio =
            _activeAudioUrl.startsWith('https://') ||
            _activeAudioUrl.startsWith('http://');
        final String msg;
        if (rawMsg.contains('UNSUPPORTED_CODEC')) {
          msg = 'Could not open codec ($rawMsg)';
        } else if (isAudioError && isHttpAudio) {
          msg = 'Can not open external file $_activeAudioUrl ($rawMsg)';
        } else if (!_loaded && code != 0 && isHttpVideo) {
          msg = 'Failed to open $_activeVideoUrl ($rawMsg)';
        } else if (_loaded && code != 0 && isHttpVideo) {
          msg = 'tcp: ffurl_read returned $code ($rawMsg)';
        } else {
          msg = rawMsg;
        }
        final clearPlaying = isFatalError && _state.playing;
        final clearBuffering = _state.buffering;
        if (clearPlaying || clearBuffering) {
          _state = _state.copyWith(
            playing: clearPlaying ? false : _state.playing,
            buffering: clearBuffering ? false : _state.buffering,
          );
          if (clearPlaying) {
            _playStateGen++;
            _addSafe(_playingController, false);
          }
          if (clearBuffering) {
            _addSafe(_bufferingController, false);
          }
        }
        if (isFatalError && !_firstFrameCompleter.isCompleted) {
          _firstFrameCompleter.complete();
        }
        _addSafe(
          _logController,
          PlayerLog(prefix: 'bilimpv', level: 'error', text: msg),
        );
        _addSafe(_errorController, msg);
      default:
        break;
    }
  }

  Map<String, String> _buildEffectiveHeaders(Map<String, String>? perMedia) {
    final out = <String, String>{};
    if (_userAgent != null && _userAgent!.isNotEmpty) {
      out['User-Agent'] = _userAgent!;
    }
    out.addAll(_mediaHeaders);
    if (perMedia != null) {
      out.addAll(perMedia);
    }
    return out;
  }

  Tracks _buildTracks({
    required int width,
    required int height,
    double fps = 0.0,
  }) {
    final videoTracks = <VideoTrack>[
      VideoTrack.auto(),
      VideoTrack.no(),
      if (_hasVideoTrack)
        VideoTrack(
          '1',
          null,
          null,
          w: width > 0 ? width : null,
          h: height > 0 ? height : null,
          fps: fps > 0 ? fps : null,
          decoder: _hwdec.isNotEmpty ? _hwdec : null,
        ),
    ];
    final audioTracks = <AudioTrack>[
      AudioTrack.auto(),
      AudioTrack.no(),
      if (_hasAudioTrack) const AudioTrack('1', null, null),
    ];
    return Tracks(
      video: videoTracks,
      audio: audioTracks,
      subtitle: _state.tracks.subtitle,
    );
  }

  Track _buildActiveTrack(
    Tracks tracks, {
    SubtitleTrack? subtitle,
    bool? forceAudioOnly,
    bool resetAudio = false,
  }) {
    final currentVideo = _state.track.video;
    final currentAudio = _state.track.audio;
    final isAudioOnly = forceAudioOnly ?? (currentVideo.id == 'no');
    final video = isAudioOnly
        ? VideoTrack.no()
        : (tracks.video.length > 2 ? tracks.video[2] : VideoTrack.no());
    final audio = (!resetAudio && currentAudio.uri)
        ? currentAudio
        : (tracks.audio.length > 2 ? tracks.audio[2] : AudioTrack.no());
    return Track(
      video: video,
      audio: audio,
      subtitle: subtitle ?? _state.track.subtitle,
    );
  }

  void _updateSubtitleForPosition(Duration position) {
    if (_subtitleCues.isEmpty) return;
    final next = SubtitleParser.lookup(_subtitleCues, position);
    _emitSubtitle(next);
  }

  void _emitSubtitle(List<String> lines) {
    if (listEquals(_state.subtitle, lines)) return;
    _state = _state.copyWith(subtitle: lines);
    _addSafe(_subtitleController, lines);
  }

  static String _formatVolume(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(1);
  }

  void _addSafe<T>(StreamController<T> controller, T event) {
    if (!_disposed && !controller.isClosed) {
      controller.add(event);
    }
  }
}
