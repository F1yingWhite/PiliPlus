import 'package:PiliPlus/models_new/msg/msg_like/cursor.dart';
import 'package:PiliPlus/models_new/msg/msg_like/item.dart';

class Total {
  Cursor? cursor;
  List<MsgLikeItem>? items;

  Total({this.cursor, this.items});

  factory Total.fromJson(Map<String, dynamic> json) => Total(
    cursor: json['cursor'] is Map<String, dynamic>
        ? Cursor.fromJson(json['cursor'] as Map<String, dynamic>)
        : null,
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(MsgLikeItem.fromJson)
              .toList()
        : null,
  );
}
