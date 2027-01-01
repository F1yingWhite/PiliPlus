import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class ListItem {
  int? payMid;
  int? rank;
  int? trendType;
  String? message;
  int? mid;
  String? uname;
  String? avatar;

  ListItem({
    this.payMid,
    this.rank,
    this.trendType,
    this.message,
    this.mid,
    this.uname,
    this.avatar,
  });

  factory ListItem.fromJson(Map<String, dynamic> json) => ListItem(
    payMid: safeToInt(json['pay_mid']),
    rank: safeToInt(json['rank']),
    trendType: safeToInt(json['trend_type']),
    message: safeToString(json['message']),
    mid: safeToInt(json['mid']),
    uname: safeToString(json['uname']),
    avatar: safeToString(json['avatar']),
  );
}
