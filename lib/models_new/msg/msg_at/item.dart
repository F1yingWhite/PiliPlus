import 'package:PiliPlus/models_new/msg/msg_at/content.dart';
import 'package:PiliPlus/models_new/msg/msg_at/user.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MsgAtItem {
  int? id;
  User? user;
  MsgAtContent? item;
  int? atTime;

  MsgAtItem({this.id, this.user, this.item, this.atTime});

  factory MsgAtItem.fromJson(Map<String, dynamic> json) => MsgAtItem(
    id: safeToInt(json['id']),
    user: json['user'] is Map<String, dynamic>
        ? User.fromJson(json['user'] as Map<String, dynamic>)
        : null,
    item: json['item'] is Map<String, dynamic>
        ? MsgAtContent.fromJson(json['item'] as Map<String, dynamic>)
        : null,
    atTime: safeToInt(json['at_time']),
  );
}
