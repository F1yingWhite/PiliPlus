import 'dart:async';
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
    player.ensureSessionReady().then((_) {
      if (!player._disposed) {
        configuration.ready?.call();
      }
    });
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
  final Completer<void> _firstFrameCompleter = Completer<void>();

  Future<void> get firstFrameFuture => _firstFrameCompleter.future;

  late final Future<void> _initFuture;
  StreamSubscription<Map<String, Object?>>? _eventSub;

  int _sourceVersion = 0;
  int _seekRequestId = 0;
  int _pendingSeekRequestId = 0;
  DateTime? _pendingSeekAt;
  bool _disposed = false;

  /// Whether [dispose] has been called on this player instance.
  bool get disposed => _disposed;

  bool _opened = false;
  bool _loaded = false;
  bool _firstFrameReceived = false;
  bool _bufferEmittedForSource = false;
  bool _hasVideoTrack = false;
  bool _hasAudioTrack = false;
  String _hwdec = 'libmpv';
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
    final handle = await OhosPlayerChannel.create(diagnostics: true);
    if (_disposed) {
      if (handle != null) {
        await OhosPlayerChannel.release(handle.sessionId);
      }
      return;
    }
    if (handle == null) {
      return;
    }

    _sessionId = handle.sessionId;
    _textureId = handle.textureId;
    textureIdNotifier.value = handle.textureId;

    _eventSub = OhosPlayerChannel.events.listen(_onNativeEvent);

    // Apply initial volume if configured differently from 100%.
    if (_state.volume != 100.0) {
      await OhosPlayerChannel.setVolume(
        handle.sessionId,
        (_state.volume / 100.0).clamp(0.0, 1.0),
      );
    }

    final initialRotate = int.tryParse(_properties['video-rotate'] ?? '');
    if (initialRotate != null && initialRotate != 0) {
      await OhosPlayerChannel.setVideoRotation(handle.sessionId, initialRotate);
    }

    final initialAf = _properties['af'];
    if (initialAf != null && initialAf.isNotEmpty) {
      await OhosPlayerChannel.setProperty(handle.sessionId, 'af', initialAf);
    }
    final initialLavfi = _properties['lavfi-complex'];
    if (initialLavfi != null && initialLavfi.isNotEmpty) {
      await OhosPlayerChannel.setProperty(
        handle.sessionId,
        'lavfi-complex',
        _stripOuterQuotes(initialLavfi),
      );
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
    _sourceVersion++;
    _opened = true;
    _loaded = false;
    _firstFrameReceived = false;
    _bufferEmittedForSource = false;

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
    _hasVideoTrack = parsed.isEdl && !explicitAudioOnly;
    _hasAudioTrack = parsed.audioUrl.isNotEmpty || !parsed.isEdl;

    // Reset subtitle output when switching media; external subtitle tracks are
    // re-selected by PiliPlus via [setSubtitleTrack].
    _subtitleCues = const <SubtitleCue>[];

    final startPos = target.start ?? Duration.zero;
    final prevPlaying = _state.playing;
    final prevDuration = _state.duration;
    final newTracks = _buildTracks(width: 0, height: 0);
    final newTrack = _buildActiveTrack(newTracks);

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
    _addSafe(_completedController, false);
    _addSafe(_bufferingController, true);
    _addSafe(_positionController, startPos);
    _addSafe(_tracksController, newTracks);
    _addSafe(_trackController, newTrack);
    _addSafe(_subtitleController, const <String>['', '']);

    final sid = _sessionId;
    if (sid == null) return;

    await OhosPlayerChannel.setAudioOnly(sid, explicitAudioOnly);

    // Apply optional per-media rotation before opening.
    final rotateRaw = extras?['video-rotate']?.toString();
    if (rotateRaw != null) {
      final deg = int.tryParse(rotateRaw);
      if (deg != null) {
        _properties['video-rotate'] = deg.toString();
        videoRotationNotifier.value = ((deg % 360) + 360) % 360;
        await OhosPlayerChannel.setVideoRotation(sid, deg);
      }
    }

    final mergedHeaders = _buildEffectiveHeaders(target.httpHeaders);
    final proxy =
        extras?['http-proxy']?.toString() ?? _properties['http-proxy'] ?? '';
    final videoBackups = _parseBackupList(extras?['bili-video-backups']);
    final audioBackups = _parseBackupList(extras?['bili-audio-backups']);

    final rawLavfi = extras?['lavfi-complex']?.toString() ?? '';
    final normalizedLavfi = _stripOuterQuotes(rawLavfi);
    _properties['lavfi-complex'] = normalizedLavfi;
    await OhosPlayerChannel.setProperty(sid, 'lavfi-complex', normalizedLavfi);

    await OhosPlayerChannel.open(
      sessionId: sid,
      videoUrl: parsed.videoUrl,
      audioUrl: parsed.audioUrl,
      videoBackups: videoBackups,
      audioBackups: audioBackups,
      headers: mergedHeaders,
      proxy: proxy,
      startSeconds: startPos.inMilliseconds / 1000.0,
      sourceVersion: _sourceVersion,
      autoPlay: play,
    );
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

    // If replaying from EOF (e.g. single-cycle audio mode), rewind first.
    if (_state.completed) {
      await seek(Duration.zero);
    }

    await OhosPlayerChannel.play(sid);
    if (!_disposed && (!_state.playing || _state.completed)) {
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

    await OhosPlayerChannel.pause(sid);
    if (!_disposed && _state.playing) {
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
    final sid = _sessionId;
    if (sid != null) {
      await OhosPlayerChannel.pause(sid);
    }
    _opened = false;
    _loaded = false;
    _firstFrameReceived = false;
    _current = const <Media>[];
    _subtitleCues = const <SubtitleCue>[];
    videoRectNotifier.value = null;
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
      subtitle: const <String>['', ''],
    );
    _addSafe(_sizeController, const (0, 0));
    _addSafe(_playingController, false);
    _addSafe(_bufferingController, false);
    _addSafe(_positionController, Duration.zero);
    _addSafe(_durationController, Duration.zero);
    _addSafe(_subtitleController, const <String>['', '']);
  }

  /// Seeks to [duration].
  Future<void> seek(Duration duration) async {
    if (_disposed) return;
    await _initFuture;
    if (_disposed) return;
    final sid = _sessionId;
    if (sid == null) return;

    final clamped = duration < Duration.zero ? Duration.zero : duration;
    _seekRequestId++;
    _pendingSeekRequestId = _seekRequestId;
    _pendingSeekAt = DateTime.now();
    _state = _state.copyWith(position: clamped, completed: false);
    _addSafe(_positionController, clamped);
    _updateSubtitleForPosition(clamped);

    await OhosPlayerChannel.seek(
      sid,
      clamped.inMilliseconds / 1000.0,
      requestId: _seekRequestId,
      precise: true,
    );
  }

  /// Sets playback speed multiplier (0.25 .. 4.0).
  Future<void> setRate(double rate) async {
    if (_disposed) return;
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
    if (_disposed) return;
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
      _properties['audio-files'] = track.id;
      final sid = _sessionId;
      if (sid != null && _activeVideoUrl.isNotEmpty) {
        _sourceVersion++;
        await OhosPlayerChannel.open(
          sessionId: sid,
          videoUrl: _activeVideoUrl,
          audioUrl: track.id,
          headers: _buildEffectiveHeaders(null),
          proxy: _properties['http-proxy'] ?? '',
          startSeconds: _state.position.inMilliseconds / 1000.0,
          sourceVersion: _sourceVersion,
          autoPlay: _state.playing,
        );
      }
    }
  }

  /// Selects or loads an external subtitle track (`SubtitleTrack.no()`,
  /// `memory://<WebVTT>`, or a local `.vtt`/`.srt` file path).
  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    if (_disposed) return;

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
      final path = track.id.startsWith('file://')
          ? track.id.substring('file://'.length)
          : track.id;
      if (!path.startsWith('http://') && !path.startsWith('https://')) {
        try {
          final file = File(path);
          if (file.existsSync()) {
            rawContent = await file.readAsString();
          }
        } catch (_) {
          rawContent = null;
        }
      }
    }

    if (_disposed) return;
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

    final sid = _sessionId;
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
        videoRotationNotifier.value = normalized;
        final vp = _state.videoParams.copyWith(rotate: normalized);
        _state = _state.copyWith(videoParams: vp);
        _addSafe(_videoParamsController, vp);
        if (sid != null) {
          await OhosPlayerChannel.setVideoRotation(sid, normalized);
        }
      case 'vid':
      case 'file-local-options/vid':
        final audioOnly = value == 'no';
        if (sid != null) {
          await OhosPlayerChannel.setAudioOnly(sid, audioOnly);
        }
      case 'user-agent':
        _userAgent = value;
      case 'referrer':
        setMediaHeader(referer: value);
      case 'af':
        if (sid != null) {
          await OhosPlayerChannel.setProperty(sid, 'af', value);
        }
      case 'lavfi-complex':
        final normalized = _stripOuterQuotes(value);
        _properties['lavfi-complex'] = normalized;
        if (sid != null) {
          await OhosPlayerChannel.setProperty(sid, 'lavfi-complex', normalized);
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

  void _onNativeEvent(Map<String, Object?> payload) {
    if (_disposed) return;
    final sid = (payload['sessionId'] as num?)?.toInt();
    if (sid == null || sid != _sessionId) return;

    final sourceVersion = (payload['sourceVersion'] as num?)?.toInt() ?? 0;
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
    final width = (payload['width'] as num?)?.toInt() ?? 0;
    final height = (payload['height'] as num?)?.toInt() ?? 0;
    final rotation = (payload['videoRotation'] as num?)?.toInt() ?? 0;
    final paused = payload['paused'] == true;
    final buffering = payload['buffering'] == true;
    final eof = payload['eof'] == true;
    final loaded = payload['loaded'] == true;
    final speed = (payload['speed'] as num?)?.toDouble() ?? _state.rate;
    final hwdec = payload['hwdec']?.toString() ?? '';
    final videoFps = (payload['videoFps'] as num?)?.toDouble() ?? 0.0;

    if (hwdec.isNotEmpty) {
      _hwdec = hwdec;
    }
    if (loaded) {
      _loaded = true;
    }

    final pos = Duration(
      milliseconds: (posSec * 1000).round().clamp(0, 1 << 50),
    );
    final dur = Duration(
      milliseconds: (durSec * 1000).round().clamp(0, 1 << 50),
    );
    final buf = Duration(
      milliseconds: (bufSec * 1000).round().clamp(0, 1 << 50),
    );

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
      _addSafe(_playingController, effectivePlaying);
    }
    if (completedChanged) {
      _addSafe(_completedController, effectiveEof);
      if (effectiveEof && _state.playlistMode == PlaylistMode.single) {
        seek(Duration.zero).then((_) => play());
      }
    }
  }

  void _handleDiscretePayload(Map<String, Object?> payload) {
    final kind = payload['kind']?.toString() ?? '';
    switch (kind) {
      case 'ready':
        _loaded = true;
        final durSec = (payload['duration'] as num?)?.toDouble() ?? 0.0;
        if (durSec > 0) {
          final dur = Duration(milliseconds: (durSec * 1000).round());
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
        final width = (payload['width'] as num?)?.toInt() ?? _state.width;
        final height = (payload['height'] as num?)?.toInt() ?? _state.height;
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
        final reqId = (payload['requestId'] as num?)?.toInt() ?? 0;
        if (reqId == 0 || reqId >= _pendingSeekRequestId) {
          _pendingSeekRequestId = 0;
          _pendingSeekAt = null;
        }
        final posSec = (payload['position'] as num?)?.toDouble() ?? -1.0;
        if (posSec >= 0) {
          final pos = Duration(milliseconds: (posSec * 1000).round());
          _state = _state.copyWith(position: pos);
          _addSafe(_positionController, pos);
          _updateSubtitleForPosition(pos);
        }
      case 'eof':
        final wasPlaying = _state.playing;
        final wasCompleted = _state.completed;
        _state = _state.copyWith(playing: false, completed: true);
        if (wasPlaying) {
          _addSafe(_playingController, false);
        }
        if (!wasCompleted) {
          _addSafe(_completedController, true);
        }
        if (_state.playlistMode == PlaylistMode.single) {
          seek(Duration.zero).then((_) => play());
        }
      case 'error':
        final code = (payload['errorCode'] as num?)?.toInt() ?? -1;
        final rawMsg = payload['errorMessage']?.toString() ?? 'Playback error';
        final isAudioError = rawMsg.contains('音轨');
        final isHttpVideo =
            _activeVideoUrl.startsWith('https://') ||
            _activeVideoUrl.startsWith('http://');
        final isHttpAudio =
            _activeAudioUrl.startsWith('https://') ||
            _activeAudioUrl.startsWith('http://');
        final String msg;
        if (isAudioError && isHttpAudio) {
          msg = 'Can not open external file $_activeAudioUrl ($rawMsg)';
        } else if (!_loaded && code != 0 && isHttpVideo) {
          msg = 'Failed to open $_activeVideoUrl ($rawMsg)';
        } else if (_loaded && code != 0 && isHttpVideo) {
          msg = 'tcp: ffurl_read returned $code ($rawMsg)';
        } else {
          msg = rawMsg;
        }
        if (!_loaded && _state.playing) {
          _state = _state.copyWith(playing: false);
          _addSafe(_playingController, false);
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

  Track _buildActiveTrack(Tracks tracks) {
    return Track(
      video: tracks.video.length > 2 ? tracks.video[2] : VideoTrack.no(),
      audio: tracks.audio.length > 2 ? tracks.audio[2] : AudioTrack.no(),
      subtitle: _state.track.subtitle,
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
