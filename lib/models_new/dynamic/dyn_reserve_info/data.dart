import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class ReserveInfoData {
  int? id;
  String? title;
  int? livePlanStartTime;

  ReserveInfoData({
    this.id,
    this.title,
    this.livePlanStartTime,
  });

  factory ReserveInfoData.fromJson(Map<String, dynamic> json) =>
      ReserveInfoData(
        id: safeToInt(json['id']),
        title: safeToString(json['title']),
        livePlanStartTime: safeToInt(json['live_plan_start_time']),
      );
}
