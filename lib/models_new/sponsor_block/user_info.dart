import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class UserInfo {
  final int viewCount;
  final double minutesSaved;
  final int segmentCount;

  const UserInfo({
    required this.viewCount,
    required this.minutesSaved,
    required this.segmentCount,
  });

  factory UserInfo.fromJson(Map<String, dynamic> json) {
    final rawViewCount = json['viewCount'];
    final rawMinutesSaved = json['minutesSaved'];
    final rawSegmentCount = json['segmentCount'];
    return UserInfo(
      viewCount: rawViewCount is num && !rawViewCount.isFinite
          ? 0
          : (safeToInt(rawViewCount) ?? 0),
      minutesSaved: rawMinutesSaved is num && rawMinutesSaved.isFinite
          ? rawMinutesSaved.toDouble()
          : 0.0,
      segmentCount: rawSegmentCount is num && !rawSegmentCount.isFinite
          ? 0
          : (safeToInt(rawSegmentCount) ?? 0),
    );
  }

  @override
  String toString() {
    String minutes = DurationUtils.formatTimeDuration(
      Duration(minutes: minutesSaved.isFinite ? minutesSaved.round() : 0),
    );
    if (minutes.isEmpty) {
      minutes = '0分钟';
    }
    return ('您提交了 ${NumUtils.formatPositiveDecimal(segmentCount)} 片段\n'
        '您为大家节省了 ${NumUtils.formatPositiveDecimal(viewCount)} 片段\n'
        '($minutes 的生命)');
  }
}
