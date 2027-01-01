import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class BlackListItem {
  int? mid;
  int? mtime;
  String? uname;
  String? face;

  BlackListItem({
    this.mid,
    this.mtime,
    this.uname,
    this.face,
  });

  factory BlackListItem.fromJson(Map<String, dynamic> json) => BlackListItem(
    mid: safeToInt(json['mid']),
    mtime: safeToInt(json['mtime']),
    uname: safeToString(json['uname']),
    face: safeToString(json['face']),
  );
}
