import 'package:PiliPlus/models_new/msg/msg_like/latest.dart';
import 'package:PiliPlus/models_new/msg/msg_like/total.dart';

class MsgLikeData {
  Latest? latest;
  Total? total;

  MsgLikeData({this.latest, this.total});

  factory MsgLikeData.fromJson(Map<String, dynamic> json) => MsgLikeData(
    latest: json['latest'] is Map<String, dynamic>
        ? Latest.fromJson(json['latest'] as Map<String, dynamic>)
        : null,
    total: json['total'] is Map<String, dynamic>
        ? Total.fromJson(json['total'] as Map<String, dynamic>)
        : null,
  );
}
