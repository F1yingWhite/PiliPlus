import 'package:PiliPlus/models_new/space/space_shop/item.dart';
import 'package:PiliPlus/utils/parse_bool.dart';

class SpaceShopData {
  List<SpaceShopItem>? data;
  bool? showMoreTab;
  String? clickUrl;
  String? showMoreDesc;
  bool? haveNextPage;

  SpaceShopData({
    this.data,
    this.showMoreTab,
    this.clickUrl,
    this.showMoreDesc,
    this.haveNextPage,
  });

  factory SpaceShopData.fromJson(Map<String, dynamic> json) => SpaceShopData(
    data: json['data'] is List
        ? (json['data'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceShopItem.fromJson)
              .toList()
        : null,
    showMoreTab: safeToBool(json['showMoreTab']),
    clickUrl: json['clickUrl'] is String ? json['clickUrl'] as String : null,
    showMoreDesc: json['showMoreDesc'] is String
        ? json['showMoreDesc'] as String
        : null,
    haveNextPage: safeToBool(json['haveNextPage']),
  );
}
