import 'package:flutter/foundation.dart' show listEquals;

/// A selectable video track.
class VideoTrack {
  final String id;
  final String? title;
  final String? language;
  final bool? image;
  final bool? albumart;
  final String? codec;
  final String? decoder;
  final int? w;
  final int? h;
  final int? channelscount;
  final String? channels;
  final int? samplerate;
  final double? fps;
  final int? bitrate;
  final int? rotate;
  final double? par;
  final int? audiochannels;

  const VideoTrack(
    this.id,
    this.title,
    this.language, {
    this.image,
    this.albumart,
    this.codec,
    this.decoder,
    this.w,
    this.h,
    this.channelscount,
    this.channels,
    this.samplerate,
    this.fps,
    this.bitrate,
    this.rotate,
    this.par,
    this.audiochannels,
  });

  factory VideoTrack.auto() => const VideoTrack('auto', null, null);

  factory VideoTrack.no() => const VideoTrack('no', null, null);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VideoTrack && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'VideoTrack($id, $title, $language, codec: $codec, w: $w, h: $h, fps: $fps)';
}

/// A selectable audio track.
class AudioTrack {
  final String id;
  final String? title;
  final String? language;
  final bool uri;
  final bool data;
  final bool? image;
  final bool? albumart;
  final String? codec;
  final String? decoder;
  final int? w;
  final int? h;
  final int? channelscount;
  final String? channels;
  final int? samplerate;
  final double? fps;
  final int? bitrate;
  final int? rotate;
  final double? par;
  final int? audiochannels;

  const AudioTrack(
    this.id,
    this.title,
    this.language, {
    this.uri = false,
    this.data = false,
    this.image,
    this.albumart,
    this.codec,
    this.decoder,
    this.w,
    this.h,
    this.channelscount,
    this.channels,
    this.samplerate,
    this.fps,
    this.bitrate,
    this.rotate,
    this.par,
    this.audiochannels,
  });

  factory AudioTrack.auto() => const AudioTrack('auto', null, null);

  factory AudioTrack.no() => const AudioTrack('no', null, null);

  factory AudioTrack.uri(String uri, {String? title, String? language}) =>
      AudioTrack(uri, title, language, uri: true);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AudioTrack && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'AudioTrack($id, $title, $language, codec: $codec, channels: $channels, samplerate: $samplerate)';
}

/// A selectable subtitle track (embedded, file URI, or `memory://` data).
class SubtitleTrack {
  final String id;
  final String? title;
  final String? language;
  final bool uri;
  final bool data;
  final bool? image;
  final bool? albumart;
  final String? codec;
  final String? decoder;
  final int? w;
  final int? h;
  final int? channelscount;
  final String? channels;
  final int? samplerate;
  final double? fps;
  final int? bitrate;
  final int? rotate;
  final double? par;
  final int? audiochannels;

  const SubtitleTrack(
    this.id,
    this.title,
    this.language, {
    this.uri = false,
    this.data = false,
    this.image,
    this.albumart,
    this.codec,
    this.decoder,
    this.w,
    this.h,
    this.channelscount,
    this.channels,
    this.samplerate,
    this.fps,
    this.bitrate,
    this.rotate,
    this.par,
    this.audiochannels,
  });

  factory SubtitleTrack.auto() => const SubtitleTrack('auto', null, null);

  factory SubtitleTrack.no() => const SubtitleTrack('no', null, null);

  factory SubtitleTrack.uri(String uri, {String? title, String? language}) =>
      SubtitleTrack(uri, title, language, uri: true);

  factory SubtitleTrack.data(String data, {String? title, String? language}) =>
      SubtitleTrack(data, title, language, data: true);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SubtitleTrack && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'SubtitleTrack($id, $title, $language, uri: $uri, data: $data)';
}

/// Currently active tracks for video, audio, and subtitles.
class Track {
  final VideoTrack video;
  final AudioTrack audio;
  final SubtitleTrack subtitle;

  const Track({
    this.video = const VideoTrack('auto', null, null),
    this.audio = const AudioTrack('auto', null, null),
    this.subtitle = const SubtitleTrack('auto', null, null),
  });

  Track copyWith({
    VideoTrack? video,
    AudioTrack? audio,
    SubtitleTrack? subtitle,
  }) {
    return Track(
      video: video ?? this.video,
      audio: audio ?? this.audio,
      subtitle: subtitle ?? this.subtitle,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Track &&
        other.video == video &&
        other.audio == audio &&
        other.subtitle == subtitle;
  }

  @override
  int get hashCode => Object.hash(video, audio, subtitle);

  @override
  String toString() =>
      'Track(video: $video, audio: $audio, subtitle: $subtitle)';
}

/// All available tracks for the current media.
class Tracks {
  final List<VideoTrack> video;
  final List<AudioTrack> audio;
  final List<SubtitleTrack> subtitle;

  const Tracks({
    this.video = const <VideoTrack>[
      VideoTrack('auto', null, null),
      VideoTrack('no', null, null),
    ],
    this.audio = const <AudioTrack>[
      AudioTrack('auto', null, null),
      AudioTrack('no', null, null),
    ],
    this.subtitle = const <SubtitleTrack>[
      SubtitleTrack('auto', null, null),
      SubtitleTrack('no', null, null),
    ],
  });

  Tracks copyWith({
    List<VideoTrack>? video,
    List<AudioTrack>? audio,
    List<SubtitleTrack>? subtitle,
  }) {
    return Tracks(
      video: video ?? this.video,
      audio: audio ?? this.audio,
      subtitle: subtitle ?? this.subtitle,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Tracks &&
        listEquals(other.video, video) &&
        listEquals(other.audio, audio) &&
        listEquals(other.subtitle, subtitle);
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(video),
    Object.hashAll(audio),
    Object.hashAll(subtitle),
  );

  @override
  String toString() =>
      'Tracks(video: $video, audio: $audio, subtitle: $subtitle)';
}
