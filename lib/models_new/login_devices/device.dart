import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class LoginDevice {
  String? deviceName;
  bool? isCurrentDevice;
  String? latestLoginAt;
  String? source;

  LoginDevice({
    this.deviceName,
    this.isCurrentDevice,
    this.latestLoginAt,
    this.source,
  });

  factory LoginDevice.fromJson(Map<String, dynamic> json) => LoginDevice(
    deviceName: safeToString(json['device_name']),
    isCurrentDevice: safeToBool(json['is_current_device']),
    latestLoginAt: safeToString(json['latest_login_at']),
    source: safeToString(json['source']),
  );
}
