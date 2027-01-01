import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class MemberTagItemModel {
  MemberTagItemModel({
    this.count,
    this.name,
    this.tagid,
    this.tip,
  });

  int? count;
  String? name;
  int? tagid;
  String? tip;

  MemberTagItemModel.fromJson(Map<String, dynamic> json) {
    count = safeToInt(json['count']);
    name = safeToString(json['name']);
    tagid = safeToInt(json['tagid']);
    tip = safeToString(json['tip']);
  }

  MemberTagItemModel.fromCreate(
    ({int tagid, String tagName}) res, {
    this.count = 0,
  }) {
    tagid = res.tagid;
    name = res.tagName;
  }
}
