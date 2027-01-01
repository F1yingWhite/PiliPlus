import 'package:PiliPlus/models_new/live/live_feed_index/card_data.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class LiveCardList {
  final String? cardType;
  final CardData? cardData;

  const LiveCardList({this.cardType, this.cardData});

  factory LiveCardList.fromJson(Map<String, dynamic> json) => LiveCardList(
    cardType: safeToString(json['card_type']),
    cardData: switch (json['card_data']) {
      final Map<String, dynamic> v => CardData.fromJson(v),
      _ => null,
    },
  );

  static const kAreaEntrance = LiveCardList(cardData: CardData.kAreaEntrance);
}
