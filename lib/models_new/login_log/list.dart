import 'package:PiliPlus/utils/parse_string.dart';

class LoginLogItem {
  final String ip;
  final String timeAt;
  final String geo;

  const LoginLogItem({
    required this.ip,
    required this.timeAt,
    required this.geo,
  });

  factory LoginLogItem.fromJson(Map<String, dynamic> json) => LoginLogItem(
    ip: safeToString(json['ip']) ?? '',
    timeAt: safeToString(json['time_at']) ?? '',
    geo: safeToString(json['geo']) ?? '',
  );
}
