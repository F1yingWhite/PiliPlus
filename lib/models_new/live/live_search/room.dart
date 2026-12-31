import 'package:PiliPlus/models_new/live/live_search/room_item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Room {
  List<LiveSearchRoomItemModel>? list;
  int? totalRoom;

  Room({this.list, this.totalRoom});

  factory Room.fromJson(Map<String, dynamic> json) => Room(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(LiveSearchRoomItemModel.fromJson)
              .toList()
        : null,
    totalRoom: safeToInt(json['total_room']),
  );
}
