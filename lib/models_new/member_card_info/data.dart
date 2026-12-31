import 'package:PiliPlus/models_new/member_card_info/card.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class MemberCardInfoData {
  Card? card;
  int? archiveCount;
  int? follower;

  MemberCardInfoData({
    this.card,
    this.archiveCount,
    this.follower,
  });

  factory MemberCardInfoData.fromJson(Map<String, dynamic> json) =>
      MemberCardInfoData(
        card: json['card'] is Map<String, dynamic>
            ? Card.fromJson(json['card'] as Map<String, dynamic>)
            : null,
        archiveCount: safeToInt(json['archive_count']),
        follower: safeToInt(json['follower']),
      );
}
