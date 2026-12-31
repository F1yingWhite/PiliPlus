import 'package:PiliPlus/utils/parse_int.dart';

class Medal {
  int intimacy;
  int nextIntimacy;

  int todayFeed;
  int dayLimit;

  int wearingStatus;

  Medal({
    required this.intimacy,
    required this.nextIntimacy,
    required this.todayFeed,
    required this.dayLimit,
    required this.wearingStatus,
  });

  factory Medal.fromJson(Map<String, dynamic> json) => Medal(
    intimacy: safeToInt(json['intimacy']) ?? 0,
    nextIntimacy: safeToInt(json['next_intimacy']) ?? 0,
    todayFeed: safeToInt(json['today_feed']) ?? 0,
    dayLimit: safeToInt(json['day_limit']) ?? 0,
    wearingStatus: safeToInt(json['wearing_status']) ?? 0,
  );
}
