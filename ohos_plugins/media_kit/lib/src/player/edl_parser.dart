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

bool _isNewStreamDirective(String directive) {
  return directive == '!new_stream' || directive.startsWith('!new_stream,');
}

/// Parses plain URIs and mpv `edl://` dual-track DASH URIs used by PiliPlus:
///
/// ```
/// edl://!no_chapters;%<byteLen>%<video>;!new_stream;!no_chapters;%<byteLen>%<audio>
/// ```
///
/// Uses UTF-8 byte offsets for `%<len>%<payload>` entries so URLs containing
/// `;` or local file paths containing CJK characters split cleanly.
/// Multi-segment sequential `edl://` URIs (without `!new_stream` separating two
/// single-entry streams) are passed intact to native `libbilimpv`.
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
  var hasNewStreamBetweenFirstTwo = false;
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
          if (payload.isNotEmpty) {
            if (payload.startsWith('!')) {
              if (_isNewStreamDirective(payload) && entries.length == 1) {
                hasNewStreamBetweenFirstTwo = true;
              }
            } else {
              entries.add(payload);
            }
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
    if (raw.isNotEmpty) {
      if (raw.startsWith('!')) {
        if (_isNewStreamDirective(raw) && entries.length == 1) {
          hasNewStreamBetweenFirstTwo = true;
        }
      } else {
        entries.add(raw);
      }
    }
  }

  if (entries.length == 2 && hasNewStreamBetweenFirstTwo) {
    return ParsedMediaSource(
      videoUrl: entries[0],
      audioUrl: entries[1],
      isEdl: true,
    );
  }

  return ParsedMediaSource(
    videoUrl: uri,
    audioUrl: fallbackAudio,
    isEdl: true,
  );
}
