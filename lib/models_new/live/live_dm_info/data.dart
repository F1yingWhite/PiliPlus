import 'package:PiliPlus/models_new/live/live_dm_info/host_list.dart';

class LiveDmInfoData {
  String token;
  List<HostList> hostList;

  LiveDmInfoData({
    required this.token,
    required this.hostList,
  });

  factory LiveDmInfoData.fromJson(Map<String, dynamic> json) => LiveDmInfoData(
    token: json['token'] is String ? json['token'] as String : '',
    hostList: json['host_list'] is List
        ? (json['host_list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(HostList.fromJson)
              .toList()
        : <HostList>[],
  );
}
