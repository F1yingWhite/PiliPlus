import 'package:media_kit/src/models/audio_device.dart';
import 'package:media_kit/src/models/audio_params.dart';
import 'package:media_kit/src/models/playable.dart';
import 'package:media_kit/src/models/player_log.dart';
import 'package:media_kit/src/models/track.dart';
import 'package:media_kit/src/models/video_params.dart';

/// Reactive broadcast streams exposed by `Player.stream`.
class PlayerStream {
  final Stream<Playlist> playlist;
  final Stream<bool> playing;
  final Stream<bool> completed;
  final Stream<Duration> position;
  final Stream<Duration> duration;
  final Stream<double> volume;
  final Stream<double> rate;
  final Stream<double> pitch;
  final Stream<bool> buffering;
  final Stream<double> bufferingPercentage;
  final Stream<Duration> buffer;
  final Stream<PlaylistMode> playlistMode;
  final Stream<bool> shuffle;
  final Stream<String> error;
  final Stream<AudioParams> audioParams;
  final Stream<VideoParams> videoParams;
  final Stream<double?> audioBitrate;
  final Stream<AudioDevice> audioDevice;
  final Stream<List<AudioDevice>> audioDevices;
  final Stream<Track> track;
  final Stream<Tracks> tracks;
  final Stream<int> width;
  final Stream<int> height;
  final Stream<(int, int)> size;
  final Stream<List<String>> subtitle;
  final Stream<PlayerLog> log;

  const PlayerStream({
    required this.playlist,
    required this.playing,
    required this.completed,
    required this.position,
    required this.duration,
    required this.volume,
    required this.rate,
    required this.pitch,
    required this.buffering,
    required this.bufferingPercentage,
    required this.buffer,
    required this.playlistMode,
    required this.shuffle,
    required this.error,
    required this.audioParams,
    required this.videoParams,
    required this.audioBitrate,
    required this.audioDevice,
    required this.audioDevices,
    required this.track,
    required this.tracks,
    required this.width,
    required this.height,
    required this.size,
    required this.subtitle,
    required this.log,
  });
}
