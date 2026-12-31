import 'package:PiliPlus/utils/parse_int.dart';

class LiveFansWearing {
  DetailV2? detailV2;

  LiveFansWearing({
    this.detailV2,
  });

  factory LiveFansWearing.fromJson(Map<String, dynamic> json) {
    return LiveFansWearing(
      detailV2: json['detail_v2'] is Map<String, dynamic>
          ? DetailV2.fromJson(json['detail_v2'] as Map<String, dynamic>)
          : null,
    );
  }
}

class DetailV2 {
  int? uid;
  int? level;
  String? medalColorName;
  String? medalName;
  int? medalId;
  String? medalColor;

  DetailV2({
    this.uid,
    this.level,
    this.medalColorName,
    this.medalName,
    this.medalId,
    this.medalColor,
  });

  factory DetailV2.fromJson(Map<String, dynamic> json) {
    return DetailV2(
      uid: safeToInt(json["uid"]),
      level: safeToInt(json["level"]),
      medalColorName: json["medal_color_name"] is String
          ? json["medal_color_name"] as String
          : null,
      medalName: json["medal_name"] is String
          ? json["medal_name"] as String
          : null,
      medalId: safeToInt(json["medal_id"]),
      medalColor: json["medal_color"] is String
          ? json["medal_color"] as String
          : null,
    );
  }
}
