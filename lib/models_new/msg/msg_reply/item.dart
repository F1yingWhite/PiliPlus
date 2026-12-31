import 'package:PiliPlus/models_new/msg/msg_reply/content.dart';
import 'package:PiliPlus/models_new/msg/msg_reply/user.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MsgReplyItem {
  int? id;
  User? user;
  MsgReplyContent? item;
  int? counts;
  int? isMulti;
  int? replyTime;

  MsgReplyItem({
    this.id,
    this.user,
    this.item,
    this.counts,
    this.isMulti,
    this.replyTime,
  });

  factory MsgReplyItem.fromJson(Map<String, dynamic> json) => MsgReplyItem(
    id: safeToInt(json['id']),
    user: json['user'] is Map<String, dynamic>
        ? User.fromJson(json['user'] as Map<String, dynamic>)
        : null,
    item: json['item'] is Map<String, dynamic>
        ? MsgReplyContent.fromJson(json['item'] as Map<String, dynamic>)
        : null,
    counts: safeToInt(json['counts']),
    isMulti: safeToInt(json['is_multi']),
    replyTime: safeToInt(json['reply_time']),
  );
}
