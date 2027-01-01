import 'package:PiliPlus/utils/parse_string.dart';

class NetPrice {
  String? netPrice;
  String? priceSymbol;
  String? pricePrefix;

  NetPrice({this.netPrice, this.priceSymbol, this.pricePrefix});

  factory NetPrice.fromJson(Map<String, dynamic> json) => NetPrice(
    netPrice: safeToString(json['netPrice']),
    priceSymbol: safeToString(json['priceSymbol']),
    pricePrefix: safeToString(json['pricePrefix']),
  );
}
