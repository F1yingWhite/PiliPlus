import 'package:PiliPlus/models_new/space/space_shop/below_label.dart';
import 'package:PiliPlus/models_new/space/space_shop/benefit_info.dart';
import 'package:PiliPlus/models_new/space/space_shop/cover.dart';
import 'package:PiliPlus/models_new/space/space_shop/net_price.dart';

class SpaceShopItem {
  Cover? cover;
  String? title;
  String? cardUrl;
  List<BelowLabel>? belowLabels;
  NetPrice? netPrice;
  List<BenefitInfo>? benefitInfos;
  String? itemSourceName;

  SpaceShopItem({
    this.cover,
    this.title,
    this.cardUrl,
    this.belowLabels,
    this.netPrice,
    this.benefitInfos,
    this.itemSourceName,
  });

  factory SpaceShopItem.fromJson(Map<String, dynamic> json) => SpaceShopItem(
    cover: json['cover'] is Map<String, dynamic>
        ? Cover.fromJson(json['cover'] as Map<String, dynamic>)
        : null,
    title: json['title'] is String ? json['title'] as String : null,
    cardUrl: json['cardUrl'] is String ? json['cardUrl'] as String : null,
    belowLabels: json['belowLabels'] is List
        ? (json['belowLabels'] as List)
              .whereType<Map<String, dynamic>>()
              .map(BelowLabel.fromJson)
              .toList()
        : null,
    netPrice: json['netPrice'] is Map<String, dynamic>
        ? NetPrice.fromJson(json['netPrice'] as Map<String, dynamic>)
        : null,
    benefitInfos: json['benefitInfos'] is List
        ? (json['benefitInfos'] as List)
              .whereType<Map<String, dynamic>>()
              .map(BenefitInfo.fromJson)
              .toList()
        : null,
    itemSourceName: json['itemSourceName'] is String
        ? json['itemSourceName'] as String
        : null,
  );
}
