import 'package:PiliPlus/utils/parse_int.dart';

class History {
  int? progress;
  int? duration;

  History({this.progress, this.duration});

  factory History.fromJson(Map<String, dynamic> json) => History(
    progress: safeToInt(json['progress']),
    duration: safeToInt(json['duration']),
  );
}
