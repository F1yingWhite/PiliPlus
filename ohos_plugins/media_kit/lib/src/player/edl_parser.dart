import 'dart:convert' show ascii, utf8;

/// Parsed result of an mpv `edl://` URI or plain single-track media URI.
class ParsedMediaSource {
  final String videoUrl;
  final String audioUrl;
  final bool isEdl;

  const ParsedMediaSource({
    required this.videoUrl,
    required this.audioUrl,
    required this.isEdl,
  });
}

/// Parses plain URIs and mpv `edl://` dual-track DASH URIs used by PiliPlus:
///
/// ```
/// edl://!no_chapters;%<byteLen>%<video>;!new_stream;!no_chapters;%<byteLen>%<audio>
/// ```
///
/// Uses UTF-8 byte offsets for `%<len>%<payload>` entries so URLs containing
/// `;` or local file paths containing CJK characters split cleanly.
ParsedMediaSource parseMediaUri(String uri, {String? externalAudioUrl}) {
  final fallbackAudio = (externalAudioUrl ?? '').trim();
  if (!uri.startsWith('edl://')) {
    return ParsedMediaSource(
      videoUrl: uri,
      audioUrl: fallbackAudio,
      isEdl: false,
    );
  }

  final bytes = utf8.encode(uri.substring(6));
  final entries = <String>[];
  var pos = 0;

  while (pos < bytes.length) {
    while (pos < bytes.length && bytes[pos] == 0x3B) {
      // Skip ';'
      pos++;
    }
    if (pos >= bytes.length) break;

    if (bytes[pos] == 0x25) {
      // '%<byte_length>%<payload>'
      var endLen = pos + 1;
      while (endLen < bytes.length && bytes[endLen] != 0x25) {
        endLen++;
      }
      if (endLen < bytes.length) {
        final lenText = ascii.decode(
          bytes.sublist(pos + 1, endLen),
          allowInvalid: true,
        );
        final byteLen = int.tryParse(lenText);
        if (byteLen != null &&
            byteLen >= 0 &&
            endLen + 1 + byteLen <= bytes.length) {
          final start = endLen + 1;
          final end = start + byteLen;
          final payload = utf8.decode(
            bytes.sublist(start, end),
            allowMalformed: true,
          );
          pos = end;
          // Consume trailing entry options until next ';' if any.
          while (pos < bytes.length && bytes[pos] != 0x3B) {
            pos++;
          }
          if (payload.isNotEmpty && !payload.startsWith('!')) {
            entries.add(payload);
          }
          continue;
        }
      }
    }

    var nextSemi = pos;
    while (nextSemi < bytes.length && bytes[nextSemi] != 0x3B) {
      nextSemi++;
    }
    final raw = utf8
        .decode(bytes.sublist(pos, nextSemi), allowMalformed: true)
        .trim();
    pos = nextSemi;
    if (raw.isNotEmpty && !raw.startsWith('!')) {
      entries.add(raw);
    }
  }

  if (entries.isEmpty) {
    return ParsedMediaSource(
      videoUrl: uri,
      audioUrl: fallbackAudio,
      isEdl: true,
    );
  }

  final video = entries.first;
  final audio = entries.length >= 2 ? entries[1] : fallbackAudio;
  return ParsedMediaSource(videoUrl: video, audioUrl: audio, isEdl: true);
}
