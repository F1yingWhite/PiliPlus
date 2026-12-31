import 'package:PiliPlus/models_new/bubble/tribee_info.dart';
import 'package:PiliPlus/utils/parse_bool.dart';

class BaseInfo {
  TribeInfo? tribeInfo;
  bool? isJoined;

  BaseInfo({this.tribeInfo, this.isJoined});

  factory BaseInfo.fromJson(Map<String, dynamic> json) => BaseInfo(
    tribeInfo: json['tribee_info'] is Map<String, dynamic>
        ? TribeInfo.fromJson(json['tribee_info'] as Map<String, dynamic>)
        : null,
    isJoined: safeToBool(json['is_joined']),
  );
}
