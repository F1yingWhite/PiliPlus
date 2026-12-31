import 'package:PiliPlus/models_new/msg/msg_like/content.dart';
import 'package:PiliPlus/models_new/msg/msg_like/user.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MsgLikeItem {
  int? id;
  List<User>? users;
  MsgLikeContent? item;
  int? counts;
  int? likeTime;
  int? noticeState;

  MsgLikeItem({
    this.id,
    this.users,
    this.item,
    this.counts,
    this.likeTime,
    this.noticeState,
  });

  factory MsgLikeItem.fromJson(Map<String, dynamic> json) => MsgLikeItem(
    id: safeToInt(json['id']),
    users: json['users'] is List
        ? (json['users'] as List)
              .whereType<Map<String, dynamic>>()
              .map(User.fromJson)
              .toList()
        : null,
    item: json['item'] is Map<String, dynamic>
        ? MsgLikeContent.fromJson(json['item'] as Map<String, dynamic>)
        : null,
    counts: safeToInt(json['counts']),
    likeTime: safeToInt(json['like_time']),
    noticeState: safeToInt(json['notice_state']),
  );
}
