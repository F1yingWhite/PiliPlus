import 'package:PiliPlus/utils/parse_int.dart';

class MsgFeedUnreadData {
  int at;
  int like;
  int reply;
  int sysMsg;

  MsgFeedUnreadData({
    required this.at,
    required this.like,
    required this.reply,
    required this.sysMsg,
  });

  factory MsgFeedUnreadData.fromJson(Map<String, dynamic> json) =>
      MsgFeedUnreadData(
        at: safeToInt(json['at']) ?? 0,
        like: safeToInt(json['like']) ?? 0,
        reply: safeToInt(json['reply']) ?? 0,
        sysMsg: safeToInt(json['sys_msg']) ?? 0,
      );
}
