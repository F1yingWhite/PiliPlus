import 'package:PiliPlus/models/model_avatar.dart' show Vip;
import 'package:PiliPlus/utils/parse_int.dart';

class Author {
  String? avatar;
  int? level;
  int? mid;
  String? uname;
  Vip? vip;

  Author({
    this.avatar,
    this.level,
    this.mid,
    this.uname,
    this.vip,
  });

  factory Author.fromJson(Map<String, dynamic> json) => Author(
    avatar: json['avatar'] is String ? json['avatar'] as String : null,
    level: safeToInt(json['level']),
    mid: safeToInt(json['mid']),
    uname: json['uname'] is String ? json['uname'] as String : null,
    vip: json['vip'] is Map<String, dynamic>
        ? Vip.fromJson(json['vip'] as Map<String, dynamic>)
        : null,
  );
}
