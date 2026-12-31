import 'package:PiliPlus/utils/parse_int.dart';

class ShieldUserList {
  int uid;
  String uname;

  ShieldUserList({required this.uid, required this.uname});

  factory ShieldUserList.fromJson(Map<String, dynamic> json) {
    final rawUid = json['uid'];
    return ShieldUserList(
      uid: rawUid is num && !rawUid.isFinite ? 0 : (safeToInt(rawUid) ?? 0),
      uname: json['uname'] is String ? json['uname'] as String : '',
    );
  }
}
