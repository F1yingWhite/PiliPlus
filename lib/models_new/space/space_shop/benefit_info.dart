import 'package:PiliPlus/utils/parse_string.dart';

class BenefitInfo {
  String? prefix;
  String? amount;
  dynamic suffix;

  BenefitInfo({this.prefix, this.amount, this.suffix});

  factory BenefitInfo.fromJson(Map<String, dynamic> json) => BenefitInfo(
    prefix: safeToString(json['prefix']),
    amount: safeToString(json['amount']),
    suffix: json['suffix'],
  );
}
