import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class OfficialVerify extends BaseOfficialVerify {
  String? spliceTitle;

  OfficialVerify.fromJson(Map<String, dynamic> json) : super.fromJson(json) {
    spliceTitle = safeToString(json['splice_title']);
  }
}
