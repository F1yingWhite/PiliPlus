abstract final class DurationUtils {
  static String formatDuration(num? seconds) {
    if (seconds == null || !seconds.isFinite || seconds <= 0) {
      return '00:00';
    }
    if (seconds is double) {
      final scaled = seconds * 1000;
      if (!scaled.isFinite) {
        return '00:00';
      }
      final totalMs = scaled.round();
      final totalSec = totalMs ~/ 1000;
      final ms = totalMs % 1000;
      final h = totalSec ~/ 3600;
      final m = (totalSec % 3600) ~/ 60;
      final s = totalSec % 60;
      final sms =
          '${s.toString().padLeft(2, '0')}.${ms.toString().padLeft(3, '0')}';
      return h == 0
          ? "${m.toString().padLeft(2, '0')}:$sms"
          : "${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:$sms";
    }
    final totalSec = seconds.toInt();
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    final ss = s.toString().padLeft(2, '0');
    return h == 0
        ? "${m.toString().padLeft(2, '0')}:$ss"
        : "${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:$ss";
  }

  static final _splitRegex = RegExp(r'[:：]');
  static int parseDuration(dynamic data) {
    if (data is num) {
      return data.isFinite ? data.toInt() : 0;
    }
    if (data is! String || data.isEmpty) {
      return 0;
    }
    final parts = data.split(_splitRegex);
    int duration = 0;
    int multiplier = 1;
    for (int i = parts.length - 1; i >= 0; i--) {
      final value = int.tryParse(parts[i].trim());
      if (value == null) {
        return 0;
      }
      duration += value * multiplier;
      multiplier *= 60;
    }
    return duration;
  }

  static String formatDurationBetween(int startMillis, int endMillis) =>
      formatTimeDuration(Duration(milliseconds: endMillis - startMillis));

  static String formatTimeDuration(Duration duration) {
    if (duration.isNegative) return '';
    final inDays = duration.inDays;
    final daysLeft = inDays % 365;
    final years = inDays ~/ 365;
    final months = daysLeft ~/ 30;
    final days = daysLeft % 30;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;

    final format = StringBuffer();

    if (years > 0) format.write('$years年');
    if (months > 0) format.write('$months月');
    if (days > 0) format.write('$days天');
    if (hours > 0) format.write('$hours小时');
    if (minutes > 0) format.write('$minutes分钟');

    return format.toString();
  }
}
