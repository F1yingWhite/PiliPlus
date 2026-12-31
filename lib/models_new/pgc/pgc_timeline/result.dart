import 'package:PiliPlus/models_new/pgc/pgc_timeline/episode.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class TimelineResult {
  String? date;
  int? dateTs;
  int? dayOfWeek;
  List<Episode>? episodes;
  int? isToday;

  TimelineResult({
    this.date,
    this.dateTs,
    this.dayOfWeek,
    this.episodes,
    this.isToday,
  });

  factory TimelineResult.fromJson(Map<String, dynamic> json) => TimelineResult(
    date: json['date'] is String ? json['date'] as String : null,
    dateTs: safeToInt(json['date_ts']),
    dayOfWeek: safeToInt(json['day_of_week']),
    episodes: json['episodes'] is List
        ? (json['episodes'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Episode.fromJson)
              .toList()
        : null,
    isToday: safeToInt(json['is_today']),
  );

  void addAll(TimelineResult other) {
    if (dateTs == other.dateTs) {
      if (other.episodes case final list?) {
        (episodes ??= <Episode>[]).addAll(list);
      }
    }
  }
}
