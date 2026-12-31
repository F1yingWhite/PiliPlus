import 'package:PiliPlus/models_new/msg/msg_at/cursor.dart';
import 'package:PiliPlus/models_new/msg/msg_at/item.dart';

class MsgAtData {
  Cursor? cursor;
  List<MsgAtItem>? items;

  MsgAtData({this.cursor, this.items});

  factory MsgAtData.fromJson(Map<String, dynamic> json) => MsgAtData(
    cursor: json['cursor'] is Map<String, dynamic>
        ? Cursor.fromJson(json['cursor'] as Map<String, dynamic>)
        : null,
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(MsgAtItem.fromJson)
              .toList()
        : null,
  );
}
