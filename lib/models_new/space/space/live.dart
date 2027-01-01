import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Live {
  int? roomStatus;
  int? roundStatus;
  int? liveStatus;
  String? url;
  String? title;
  String? cover;
  int? online;
  int? roomid;
  int? broadcastType;
  int? onlineHidden;
  String? link;

  Live({
    this.roomStatus,
    this.roundStatus,
    this.liveStatus,
    this.url,
    this.title,
    this.cover,
    this.online,
    this.roomid,
    this.broadcastType,
    this.onlineHidden,
    this.link,
  });

  factory Live.fromJson(Map<String, dynamic> json) => Live(
    roomStatus: safeToInt(json['roomStatus']),
    roundStatus: safeToInt(json['roundStatus']),
    liveStatus: safeToInt(json['liveStatus']),
    url: safeToString(json['url']),
    title: safeToString(json['title']),
    cover: safeToString(json['cover']),
    online: safeToInt(json['online']),
    roomid: safeToInt(json['roomid']),
    broadcastType: safeToInt(json['broadcast_type']),
    onlineHidden: safeToInt(json['online_hidden']),
    link: safeToString(json['link']),
  );
}
