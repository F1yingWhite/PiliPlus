/// Verbosity level for mpv log output.
enum MPVLogLevel { none, fatal, error, warn, info, v, debug, trace }

/// Structured log message emitted by the player backend.
class PlayerLog {
  final String prefix;
  final String level;
  final String text;

  const PlayerLog({
    required this.prefix,
    required this.level,
    required this.text,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PlayerLog &&
        other.prefix == prefix &&
        other.level == level &&
        other.text == text;
  }

  @override
  int get hashCode => Object.hash(prefix, level, text);

  @override
  String toString() => 'PlayerLog(prefix: $prefix, level: $level, text: $text)';
}
