import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ImUserInfosData {
  int? mid;
  String? name;
  String? face;
  String? sign;
  Vip? vip;
  Pendant? pendant;
  BaseOfficialVerify? official;

  ImUserInfosData({
    this.mid,
    this.name,
    this.face,
    this.sign,
    this.vip,
    this.pendant,
    this.official,
  });

  factory ImUserInfosData.fromJson(Map<String, dynamic> json) =>
      ImUserInfosData(
        mid: safeToInt(json['mid']),
        name: json['name'] is String ? json['name'] as String : null,
        face: json['face'] is String ? json['face'] as String : null,
        sign: json['sign'] is String ? json['sign'] as String : null,
        vip: json['vip'] is Map<String, dynamic>
            ? Vip.fromJson(json['vip'] as Map<String, dynamic>)
            : null,
        pendant: json['pendant'] is Map<String, dynamic>
            ? Pendant.fromJson(json['pendant'] as Map<String, dynamic>)
            : null,
        official: json['official'] is Map<String, dynamic>
            ? BaseOfficialVerify.fromJson(
                json['official'] as Map<String, dynamic>,
              )
            : null,
      );
}
