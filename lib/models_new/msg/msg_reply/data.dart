import 'package:PiliPlus/models_new/msg/msg_reply/cursor.dart';
import 'package:PiliPlus/models_new/msg/msg_reply/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MsgReplyData {
  Cursor? cursor;
  List<MsgReplyItem>? items;
  int? lastViewAt;

  MsgReplyData({this.cursor, this.items, this.lastViewAt});

  factory MsgReplyData.fromJson(Map<String, dynamic> json) => MsgReplyData(
    cursor: json['cursor'] is Map<String, dynamic>
        ? Cursor.fromJson(json['cursor'] as Map<String, dynamic>)
        : null,
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(MsgReplyItem.fromJson)
              .toList()
        : null,
    lastViewAt: safeToInt(json['last_view_at']),
  );
}
