import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Author {
  int? mid;
  String? name;
  String? face;
  int? level;
  int? isSeniorMember;
  Vip? vipInfo;
  Pendant? pendant;
  BaseOfficialVerify? official;

  Author({
    this.mid,
    this.name,
    this.face,
    this.level,
    this.isSeniorMember,
    this.vipInfo,
    this.pendant,
    this.official,
  });

  factory Author.fromJson(Map<String, dynamic> json) => Author(
    mid: safeToInt(json['mid']),
    name: json['name'] is String ? json['name'] as String : null,
    face: json['face'] is String ? json['face'] as String : null,
    level: safeToInt(json['level']),
    isSeniorMember: safeToInt(json['is_senior_member']),
    vipInfo: json['vip_info'] is Map<String, dynamic>
        ? Vip.fromJson(json['vip_info'] as Map<String, dynamic>)
        : null,
    pendant: json['pendant'] is Map<String, dynamic>
        ? Pendant.fromJson(json['pendant'] as Map<String, dynamic>)
        : null,
    official: json['official'] is Map<String, dynamic>
        ? BaseOfficialVerify.fromJson(json['official'] as Map<String, dynamic>)
        : null,
  );
}
