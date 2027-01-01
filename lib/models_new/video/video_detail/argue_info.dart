import 'package:PiliPlus/utils/parse_string.dart';

class ArgueInfo {
  String? argueMsg;

  ArgueInfo({this.argueMsg});

  factory ArgueInfo.fromJson(Map<String, dynamic> json) => ArgueInfo(
    argueMsg: safeToString(json['argue_msg']),
  );
}
