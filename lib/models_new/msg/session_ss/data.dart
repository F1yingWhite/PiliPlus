import 'package:PiliPlus/utils/parse_int.dart';

class SessionSsData {
  int? followStatus;
  int? pushSetting;
  int? showPushSetting;

  SessionSsData({
    this.followStatus,
    this.pushSetting,
    this.showPushSetting,
  });

  factory SessionSsData.fromJson(Map<String, dynamic> json) => SessionSsData(
    followStatus: safeToInt(json['follow_status']),
    pushSetting: safeToInt(json['push_setting']),
    showPushSetting: safeToInt(json['show_push_setting']),
  );
}
