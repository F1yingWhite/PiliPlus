import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class FollowItemModel extends UpItem {
  int? attribute;
  String? sign;
  BaseOfficialVerify? officialVerify;

  FollowItemModel({
    required super.mid,
    this.attribute,
    super.uname,
    super.face,
    this.sign,
    this.officialVerify,
  });

  factory FollowItemModel.fromJson(Map<String, dynamic> json) {
    final officialVerify = json['official_verify'];
    return FollowItemModel(
      mid: safeToInt(json['mid']) ?? 0,
      attribute: safeToInt(json['attribute']),
      uname: json['uname'] is String ? json['uname'] as String : null,
      face: json['face'] is String ? json['face'] as String : null,
      sign: json['sign'] is String ? json['sign'] as String : null,
      officialVerify: officialVerify is Map<String, dynamic>
          ? BaseOfficialVerify.fromJson(officialVerify)
          : null,
    );
  }
}
