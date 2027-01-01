import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class DescV2 {
  String? rawText;
  int? type;
  int? bizId;

  DescV2({this.rawText, this.type, this.bizId});

  factory DescV2.fromJson(Map<String, dynamic> json) => DescV2(
    rawText: safeToString(json['raw_text']),
    type: safeToInt(json['type']),
    bizId: safeToInt(json['biz_id']),
  );
}
