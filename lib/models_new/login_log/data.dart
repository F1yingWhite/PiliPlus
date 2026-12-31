import 'package:PiliPlus/models_new/login_log/list.dart';

class LoginLogData {
  List<LoginLogItem>? list;

  LoginLogData({this.list});

  factory LoginLogData.fromJson(Map<String, dynamic> json) => LoginLogData(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(LoginLogItem.fromJson)
              .toList()
        : null,
  );
}
