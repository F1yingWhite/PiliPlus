import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Staff {
  dynamic mid;
  String? title;
  String? name;
  String? face;
  Vip? vip;
  BaseOfficialVerify? official;

  Staff({
    this.mid,
    this.title,
    this.name,
    this.face,
    this.vip,
  });

  Staff.fromJson(Map<String, dynamic> json) {
    mid = safeToInt(json["mid"]);
    title = json["title"] is String ? json["title"] as String : null;
    name = json["name"] is String ? json["name"] as String : null;
    face = json["face"] is String ? json["face"] as String : null;
    vip = json["vip"] is Map<String, dynamic>
        ? Vip.fromJson(json["vip"] as Map<String, dynamic>)
        : null;
    official = json['official'] is Map<String, dynamic>
        ? BaseOfficialVerify.fromJson(json['official'] as Map<String, dynamic>)
        : null;
  }
}
