import 'package:flutter/foundation.dart' show listEquals, mapEquals;

/// Playback repeat mode for a [Playlist].
enum PlaylistMode {
  /// Stop playback at the end of the playlist.
  none,

  /// Repeat the current [Media] item indefinitely.
  single,

  /// Loop the entire [Playlist] indefinitely.
  loop,
}

/// Base class for playable media inputs passed to `Player.open`.
abstract class Playable {
  const Playable();
}

/// A single playable media item (URL, `edl://` dual-track URI, or local path).
class Media extends Playable {
  /// Resource URI (HTTP/HTTPS URL, `edl://...`, `file://...`, or filesystem path).
  final String uri;

  /// Optional per-media mpv option overrides (e.g. cache, lavfi-complex, video-rotate).
  final Map<String, dynamic>? extras;

  /// Optional HTTP headers specific to this media item.
  final Map<String, String>? httpHeaders;

  /// Optional start offset when opening the media.
  final Duration? start;

  /// Optional end offset when opening the media.
  final Duration? end;

  const Media(this.uri, {this.extras, this.httpHeaders, this.start, this.end});

  Media copyWith({
    String? uri,
    Map<String, dynamic>? extras,
    Map<String, String>? httpHeaders,
    Duration? start,
    Duration? end,
  }) {
    return Media(
      uri ?? this.uri,
      extras: extras ?? this.extras,
      httpHeaders: httpHeaders ?? this.httpHeaders,
      start: start ?? this.start,
      end: end ?? this.end,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Media &&
        other.uri == uri &&
        other.start == start &&
        other.end == end &&
        mapEquals(other.extras, extras) &&
        mapEquals(other.httpHeaders, httpHeaders);
  }

  @override
  int get hashCode => Object.hash(
    uri,
    start,
    end,
    extras == null ? null : Object.hashAllUnordered(extras!.entries),
    httpHeaders == null ? null : Object.hashAllUnordered(httpHeaders!.entries),
  );

  @override
  String toString() =>
      'Media($uri, extras: $extras, httpHeaders: $httpHeaders, start: $start, end: $end)';
}

/// An ordered collection of [Media] items with a current [index].
class Playlist extends Playable {
  final List<Media> medias;
  final int index;

  const Playlist(this.medias, {this.index = 0});

  Playlist copyWith({List<Media>? medias, int? index}) {
    return Playlist(medias ?? this.medias, index: index ?? this.index);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Playlist &&
        other.index == index &&
        listEquals(other.medias, medias);
  }

  @override
  int get hashCode => Object.hash(index, Object.hashAll(medias));

  @override
  String toString() => 'Playlist(medias: $medias, index: $index)';
}
