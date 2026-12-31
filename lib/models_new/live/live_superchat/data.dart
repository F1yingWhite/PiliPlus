import 'package:PiliPlus/models_new/live/live_superchat/item.dart';

class SuperChatData {
  List<SuperChatItem>? list;

  SuperChatData({this.list});

  factory SuperChatData.fromJson(Map<String, dynamic> json, int roomId) =>
      SuperChatData(
        list: json['list'] is List
            ? (json['list'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map((e) => SuperChatItem.fromJson(e, roomId))
                  .toList()
            : null,
      );
}
