import 'package:PiliPlus/models_new/msg/msg_like/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Latest {
  List<MsgLikeItem>? items;
  int? lastViewAt;

  Latest({this.items, this.lastViewAt});

  factory Latest.fromJson(Map<String, dynamic> json) => Latest(
    items: json['items'] is List
        ? (json['items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(MsgLikeItem.fromJson)
              .toList()
        : null,
    lastViewAt: safeToInt(json['last_view_at']),
  );
}
