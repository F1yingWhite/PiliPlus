import 'package:PiliPlus/utils/parse_int.dart';

class DanmakuPost {
  DanmakuPost({
    required this.dmid,
  });

  final int? dmid;

  factory DanmakuPost.fromJson(Map<String, dynamic> json) {
    return DanmakuPost(
      dmid: safeToInt(json["dmid"]),
    );
  }
}
