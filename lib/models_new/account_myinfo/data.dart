import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class AccountMyInfoData {
  int? mid;
  String? name;
  String? sign;
  num? coins;
  String? birthday;
  String? face;
  int? sex;

  AccountMyInfoData({
    this.mid,
    this.name,
    this.sign,
    this.coins,
    this.birthday,
    this.face,
    this.sex,
  });

  factory AccountMyInfoData.fromJson(Map<String, dynamic> json) =>
      AccountMyInfoData(
        mid: safeToInt(json['mid']),
        name: safeToString(json['name']),
        sign: safeToString(json['sign']),
        coins: safeToNum(json['coins']),
        birthday: safeToString(json['birthday']),
        face: safeToString(json['face']),
        sex: safeToInt(json['sex']),
      );
}
