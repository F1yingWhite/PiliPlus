import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class ReservationCardItem {
  int? sid;
  String? name;
  int total;
  bool isFollow;
  int? livePlanStartTime;
  String? descText1;
  String? dynamicId;
  LotteryPrizeInfo? lotteryPrizeInfo;

  ReservationCardItem({
    this.sid,
    this.name,
    required this.total,
    required this.isFollow,
    this.livePlanStartTime,
    this.descText1,
    this.dynamicId,
    this.lotteryPrizeInfo,
  });

  factory ReservationCardItem.fromJson(Map<String, dynamic> json) {
    final descText1Map = json['desc_text_1'];
    return ReservationCardItem(
      sid: safeToInt(json['sid']),
      name: json['name'] is String ? json['name'] as String : null,
      total: safeToInt(json['total']) ?? 0,
      isFollow: safeToInt(json['is_follow']) == 1,
      livePlanStartTime: safeToInt(json['live_plan_start_time']),
      descText1: descText1Map is Map && descText1Map['text'] is String
          ? nonNullOrEmptyString(descText1Map['text'] as String)
          : null,
      dynamicId: json['dynamic_id'] is String
          ? json['dynamic_id'] as String
          : null,
      lotteryPrizeInfo: json['lottery_prize_info'] is Map<String, dynamic>
          ? LotteryPrizeInfo.fromJson(
              json['lottery_prize_info'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

class LotteryPrizeInfo {
  String? text;
  String? jumpUrl;

  LotteryPrizeInfo({this.text, this.jumpUrl});

  factory LotteryPrizeInfo.fromJson(Map<String, dynamic> json) {
    return LotteryPrizeInfo(
      text: json['text'] is String ? json['text'] as String : null,
      jumpUrl: json['jump_url'] is String ? json['jump_url'] as String : null,
    );
  }
}
