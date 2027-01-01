import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class HostList {
  String? host;
  int? port;
  int? wssPort;
  int? wsPort;

  HostList({this.host, this.port, this.wssPort, this.wsPort});

  factory HostList.fromJson(Map<String, dynamic> json) => HostList(
    host: safeToString(json['host']),
    port: safeToInt(json['port']),
    wssPort: safeToInt(json['wss_port']),
    wsPort: safeToInt(json['ws_port']),
  );
}
