import 'package:PiliPlus/models_new/member/coin_like_arc/item.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class CoinLikeArcData {
  int? count;
  List<CoinLikeArcItem>? item;

  CoinLikeArcData({this.count, this.item});

  factory CoinLikeArcData.fromJson(Map<String, dynamic> json) =>
      CoinLikeArcData(
        count: safeToInt(json['count']),
        item: json['item'] is List
            ? (json['item'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(CoinLikeArcItem.fromJson)
                  .toList()
            : null,
      );
}
