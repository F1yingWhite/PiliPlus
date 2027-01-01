import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Likes {
  int? likeNum;
  String? skrTip;

  Likes({this.likeNum, this.skrTip});

  factory Likes.fromJson(Map<String, dynamic> json) => Likes(
    likeNum: safeToInt(json['like_num']),
    skrTip: safeToString(json['skr_tip']),
  );
}
