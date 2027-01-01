import 'dart:collection' show UnmodifiableListView;

/// A single timed subtitle cue parsed from WebVTT, SRT, or ASS/SSA content.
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

class _IndexedSubtitleCues extends UnmodifiableListView<SubtitleCue> {
  final List<Duration> prefixMaxEnd;
  final Duration maxCueDuration;

  _IndexedSubtitleCues._(
    super.source, {
    required this.prefixMaxEnd,
    required this.maxCueDuration,
  });

  factory _IndexedSubtitleCues.fromSorted(List<SubtitleCue> sorted) {
    final prefixMaxEnd = List<Duration>.filled(sorted.length, Duration.zero);
    var runningMaxEnd = Duration.zero;
    var maxDuration = Duration.zero;
    for (var i = 0; i < sorted.length; i++) {
      final cue = sorted[i];
      if (i == 0 || cue.end > runningMaxEnd) {
        runningMaxEnd = cue.end;
      }
      prefixMaxEnd[i] = runningMaxEnd;
      final duration = cue.end - cue.start;
      if (duration > maxDuration) {
        maxDuration = duration;
      }
    }
    return _IndexedSubtitleCues._(
      sorted,
      prefixMaxEnd: prefixMaxEnd,
      maxCueDuration: maxDuration,
    );
  }
}

/// Lightweight WebVTT / SRT / ASS / SSA parser and O(log N) lookup helper
/// for HarmonyOS subtitles.
///
/// PiliPlus feeds Bilibili subtitles to `Player.setSubtitleTrack` as
/// `memory://<WebVTT content>` or local `.vtt`/`.srt`/`.ass`/`.ssa` file paths.
abstract final class SubtitleParser {
  static final RegExp _timingLineRe = RegExp(
    r'^\s*(\d{1,2}:)?\d{1,2}:\d{2}[.,]\d{1,3}\s*-->\s*(\d{1,2}:)?\d{1,2}:\d{2}[.,]\d{1,3}',
  );
  static final RegExp _htmlTagRe = RegExp(r'<[^>]+>');
  static final RegExp _assTagRe = RegExp(r'\{[^}]*\}');
  static final RegExp _assDrawingTagRe = RegExp(r'\\p(\d+)(?![A-Za-z])');
  static final RegExp _whitespaceRe = RegExp(r'\s+');

  static List<SubtitleCue> parse(String raw) {
    if (raw.isEmpty) return const <SubtitleCue>[];

    final normalized = raw
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final lines = normalized.split('\n');

    final cues = _looksLikeAss(lines) ? _parseAss(lines) : _parseVttOrSrt(lines);
    if (cues.isEmpty) return const <SubtitleCue>[];

    cues.sort((a, b) => a.start.compareTo(b.start));
    return _IndexedSubtitleCues.fromSorted(cues);
  }

  static bool _looksLikeAss(List<String> lines) {
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final lower = line.toLowerCase();
      if (lower == '[script info]' ||
          lower == '[events]' ||
          lower.startsWith('dialogue:')) {
        return true;
      }
      if (lower.startsWith('webvtt') || _timingLineRe.hasMatch(line)) {
        return false;
      }
    }
    return false;
  }

  static bool _isVttBlockHeader(String trimmedLine) {
    return _matchesBlockKeyword(trimmedLine, 'NOTE') ||
        _matchesBlockKeyword(trimmedLine, 'STYLE') ||
        _matchesBlockKeyword(trimmedLine, 'REGION');
  }

  static bool _matchesBlockKeyword(String trimmedLine, String keyword) {
    if (trimmedLine == keyword) return true;
    if (!trimmedLine.startsWith(keyword)) return false;
    final next = trimmedLine.codeUnitAt(keyword.length);
    return next == 0x20 || next == 0x09;
  }

  static List<SubtitleCue> _parseVttOrSrt(List<String> lines) {
    final cues = <SubtitleCue>[];
    var i = 0;
    while (i < lines.length) {
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('WEBVTT')) {
        i++;
        continue;
      }
      if (_isVttBlockHeader(line)) {
        // Skip multi-line WebVTT NOTE / STYLE / REGION block until blank line.
        i++;
        while (i < lines.length && lines[i].trim().isNotEmpty) {
          i++;
        }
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
      final endToken = arrowParts[1].trim().split(_whitespaceRe).first;
      final end = _parseTimestamp(endToken);

      final textLines = <String>[];
      var j = timingIndex + 1;
      while (j < lines.length && lines[j].trim().isNotEmpty) {
        textLines.add(lines[j]);
        j++;
      }

      if (start != null &&
          end != null &&
          end >= start &&
          textLines.isNotEmpty) {
        final cleaned = _stripTags(textLines.join('\n')).trim();
        if (cleaned.isNotEmpty) {
          cues.add(SubtitleCue(start: start, end: end, text: cleaned));
        }
      }
      i = j + 1;
    }
    return cues;
  }

  static List<SubtitleCue> _parseAss(List<String> lines) {
    final hasEventsSection = lines.any(
      (line) => line.trim().toLowerCase() == '[events]',
    );
    var inEvents = !hasEventsSection;
    var startIdx = 1;
    var endIdx = 2;
    var textIdx = 9;
    var fieldCount = 10;

    final cues = <SubtitleCue>[];
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith(';')) continue;
      final lower = line.toLowerCase();

      if (line.startsWith('[') && line.endsWith(']')) {
        inEvents = lower == '[events]';
        continue;
      }
      if (!inEvents) continue;

      if (lower.startsWith('format:')) {
        final cols = line
            .substring('format:'.length)
            .split(',')
            .map((c) => c.trim().toLowerCase())
            .toList(growable: false);
        final sIdx = cols.indexOf('start');
        final eIdx = cols.indexOf('end');
        final tIdx = cols.indexOf('text');
        if (sIdx >= 0 && eIdx >= 0 && tIdx >= 0) {
          startIdx = sIdx;
          endIdx = eIdx;
          textIdx = tIdx;
          fieldCount = cols.length;
        }
        continue;
      }

      if (!lower.startsWith('dialogue:')) continue;

      final payload = line.substring('dialogue:'.length);
      final fields = _splitAssFields(payload, fieldCount);
      if (fields.length <= startIdx ||
          fields.length <= endIdx ||
          fields.length <= textIdx) {
        continue;
      }

      final start = _parseTimestamp(fields[startIdx].trim());
      final end = _parseTimestamp(fields[endIdx].trim());
      if (start == null || end == null || end < start) continue;

      final cleaned = _cleanAssText(fields[textIdx]);
      if (cleaned.isNotEmpty) {
        cues.add(SubtitleCue(start: start, end: end, text: cleaned));
      }
    }
    return cues;
  }

  static List<String> _splitAssFields(String payload, int fieldCount) {
    if (fieldCount <= 1) return <String>[payload];
    final fields = <String>[];
    var offset = 0;
    while (fields.length < fieldCount - 1) {
      final comma = payload.indexOf(',', offset);
      if (comma < 0) {
        fields.add(payload.substring(offset));
        return fields;
      }
      fields.add(payload.substring(offset, comma));
      offset = comma + 1;
    }
    fields.add(payload.substring(offset));
    return fields;
  }

  static String _cleanAssText(String rawText) {
    final sb = StringBuffer();
    var drawingMode = false;
    var lastEnd = 0;
    for (final match in _assTagRe.allMatches(rawText)) {
      if (!drawingMode && match.start > lastEnd) {
        sb.write(rawText.substring(lastEnd, match.start));
      }
      final tagBlock = match.group(0)!;
      for (final pMatch in _assDrawingTagRe.allMatches(tagBlock)) {
        final scale = int.tryParse(pMatch.group(1)!) ?? 0;
        drawingMode = scale > 0;
      }
      lastEnd = match.end;
    }
    if (!drawingMode && lastEnd < rawText.length) {
      sb.write(rawText.substring(lastEnd));
    }
    return sb
        .toString()
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\h', ' ')
        .trim();
  }

  /// Returns active subtitle text at [position] formatted as `media_kit`'s
  /// two-element `[primary, secondary]` list.
  ///
  /// Uses binary search over sorted cue start times (and precomputed prefix
  /// max-end / max-cue-duration bounds when produced by [parse]) for O(log N)
  /// lookups even with overlapping cues.
  static List<String> lookup(
    List<SubtitleCue> cues,
    Duration position, {
    Duration? maxCueDuration,
  }) {
    if (cues.isEmpty || position < cues.first.start) {
      return const <String>['', ''];
    }

    // Upper bound: largest index `hi` such that cues[hi].start <= position.
    final hi = _lastIndexWithStartLe(cues, position);
    if (hi < 0) return const <String>['', ''];

    var lo = 0;
    if (cues is _IndexedSubtitleCues) {
      if (cues.prefixMaxEnd[hi] < position) {
        return const <String>['', ''];
      }
      final loByPrefix = _firstIndexWithEndGe(cues.prefixMaxEnd, hi, position);
      final minStart = position - cues.maxCueDuration;
      final loByDuration = _firstIndexWithStartGe(cues, hi, minStart);
      lo = loByPrefix > loByDuration ? loByPrefix : loByDuration;
    } else if (maxCueDuration != null) {
      final minStart = position - maxCueDuration;
      lo = _firstIndexWithStartGe(cues, hi, minStart);
    }

    final active = <String>[];
    for (var i = lo; i <= hi; i++) {
      final cue = cues[i];
      if (position >= cue.start && position <= cue.end) {
        active.add(cue.text);
      }
    }
    if (active.isEmpty) return const <String>['', ''];
    return <String>[active.join('\n'), ''];
  }

  static int _lastIndexWithStartLe(List<SubtitleCue> cues, Duration target) {
    var left = 0;
    var right = cues.length - 1;
    var result = -1;
    while (left <= right) {
      final mid = left + ((right - left) >> 1);
      if (cues[mid].start <= target) {
        result = mid;
        left = mid + 1;
      } else {
        right = mid - 1;
      }
    }
    return result;
  }

  static int _firstIndexWithStartGe(
    List<SubtitleCue> cues,
    int hi,
    Duration minStart,
  ) {
    var left = 0;
    var right = hi;
    var result = hi + 1;
    while (left <= right) {
      final mid = left + ((right - left) >> 1);
      if (cues[mid].start >= minStart) {
        result = mid;
        right = mid - 1;
      } else {
        left = mid + 1;
      }
    }
    return result;
  }

  static int _firstIndexWithEndGe(
    List<Duration> prefixMaxEnd,
    int hi,
    Duration target,
  ) {
    var left = 0;
    var right = hi;
    var result = hi + 1;
    while (left <= right) {
      final mid = left + ((right - left) >> 1);
      if (prefixMaxEnd[mid] >= target) {
        result = mid;
        right = mid - 1;
      } else {
        left = mid + 1;
      }
    }
    return result;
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
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&');
  }
}
