import 'package:PiliPlus/models_new/pgc/pgc_timeline/result.dart';

class PgcTimeline {
  List<TimelineResult>? result;

  PgcTimeline({this.result});

  factory PgcTimeline.fromJson(Map<String, dynamic> json) => PgcTimeline(
    result: json['result'] is List
        ? (json['result'] as List)
              .whereType<Map<String, dynamic>>()
              .map(TimelineResult.fromJson)
              .toList()
        : null,
  );
}
