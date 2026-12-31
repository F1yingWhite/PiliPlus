import 'package:PiliPlus/models_new/live/live_feed_index/card_data_item.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/card_data_list_item.dart';

class CardData {
  // CardDataItem? bannerV2;
  final CardDataItem? myIdolV1;
  final CardDataItem? areaEntranceV3;
  final CardLiveItem? smallCardV1;

  const CardData({
    // this.bannerV2,
    this.myIdolV1,
    this.areaEntranceV3,
    this.smallCardV1,
  });

  factory CardData.fromJson(Map<String, dynamic> json) => CardData(
    // bannerV2: json['banner_v2'] == null
    //     ? null
    //     : CardDataItem.fromJson(json['banner_v2'] as Map<String, dynamic>),
    myIdolV1: json['my_idol_v1'] is Map<String, dynamic>
        ? CardDataItem.fromJson(json['my_idol_v1'] as Map<String, dynamic>)
        : null,
    areaEntranceV3: json['area_entrance_v3'] is Map<String, dynamic>
        ? CardDataItem.fromJson(
            json['area_entrance_v3'] as Map<String, dynamic>,
          )
        : null,
    smallCardV1: json['small_card_v1'] is Map<String, dynamic>
        ? CardLiveItem.fromJson(json['small_card_v1'] as Map<String, dynamic>)
        : null,
  );

  static const kAreaEntrance = CardData(
    areaEntranceV3: CardDataItem.kAreaEntrance,
  );
}
