/// A single timed subtitle cue parsed from WebVTT or SRT content.
class SubtitleCue {
  final Duration start;
  final Duration end;
  final String text;

  const SubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });
}

/// Lightweight WebVTT / SRT parser and lookup helper for HarmonyOS subtitles.
///
/// PiliPlus feeds Bilibili subtitles to `Player.setSubtitleTrack` as
/// `memory://<WebVTT content>` or local `.vtt`/`.srt` file paths.
abstract final class SubtitleParser {
  static final RegExp _timingLineRe = RegExp(
    r'^\s*(\d{1,2}:)?\d{1,2}:\d{2}[.,]\d{1,3}\s*-->\s*(\d{1,2}:)?\d{1,2}:\d{2}[.,]\d{1,3}',
  );
  static final RegExp _htmlTagRe = RegExp(r'<[^>]+>');

  static List<SubtitleCue> parse(String raw) {
    if (raw.isEmpty) return const <SubtitleCue>[];

    final normalized = raw
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final cues = <SubtitleCue>[];

    var i = 0;
    while (i < lines.length) {
      final line = lines[i].trim();
      if (line.isEmpty ||
          line.startsWith('WEBVTT') ||
          line.startsWith('NOTE') ||
          line.startsWith('STYLE') ||
          line.startsWith('REGION')) {
        i++;
        continue;
      }

      var timingIndex = i;
      if (!_timingLineRe.hasMatch(lines[timingIndex])) {
        // Optional cue identifier / SRT numeric index on preceding line.
        if (i + 1 < lines.length && _timingLineRe.hasMatch(lines[i + 1])) {
          timingIndex = i + 1;
        } else {
          i++;
          continue;
        }
      }

      final arrowParts = lines[timingIndex].split('-->');
      if (arrowParts.length < 2) {
        i = timingIndex + 1;
        continue;
      }
      final start = _parseTimestamp(arrowParts[0].trim());
      final endToken = arrowParts[1].trim().split(RegExp(r'\s+')).first;
      final end = _parseTimestamp(endToken);

      final textLines = <String>[];
      var j = timingIndex + 1;
      while (j < lines.length && lines[j].trim().isNotEmpty) {
        textLines.add(lines[j]);
        j++;
      }

      if (start != null && end != null && textLines.isNotEmpty) {
        final cleaned = _stripTags(textLines.join('\n')).trim();
        if (cleaned.isNotEmpty) {
          cues.add(SubtitleCue(start: start, end: end, text: cleaned));
        }
      }
      i = j + 1;
    }

    cues.sort((a, b) => a.start.compareTo(b.start));
    return cues;
  }

  /// Returns active subtitle text at [position] formatted as `media_kit`'s
  /// two-element `[primary, secondary]` list.
  static List<String> lookup(List<SubtitleCue> cues, Duration position) {
    if (cues.isEmpty) return const <String>['', ''];

    final active = <String>[];
    for (final cue in cues) {
      if (cue.start > position) {
        break;
      }
      if (position >= cue.start && position <= cue.end) {
        active.add(cue.text);
      }
    }
    if (active.isEmpty) return const <String>['', ''];
    return <String>[active.join('\n'), ''];
  }

  static Duration? _parseTimestamp(String token) {
    final normalized = token.replaceAll(',', '.');
    final parts = normalized.split(':');
    if (parts.length < 2 || parts.length > 3) return null;

    var hours = 0;
    int minutes;
    String secPart;
    if (parts.length == 3) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h == null || m == null) return null;
      hours = h;
      minutes = m;
      secPart = parts[2];
    } else {
      final m = int.tryParse(parts[0]);
      if (m == null) return null;
      minutes = m;
      secPart = parts[1];
    }

    final secParts = secPart.split('.');
    final seconds = int.tryParse(secParts[0]);
    if (seconds == null) return null;
    var millis = 0;
    if (secParts.length > 1) {
      final frac = secParts[1].padRight(3, '0').substring(0, 3);
      millis = int.tryParse(frac) ?? 0;
    }

    return Duration(
      hours: hours,
      minutes: minutes,
      seconds: seconds,
      milliseconds: millis,
    );
  }

  static String _stripTags(String input) {
    return input
        .replaceAll(_htmlTagRe, '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&quot;', '"');
  }
}
