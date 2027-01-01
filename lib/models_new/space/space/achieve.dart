import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Achieve {
  bool? isDefault;
  String? image;
  String? achieveUrl;

  Achieve({this.isDefault, this.image, this.achieveUrl});

  factory Achieve.fromJson(Map<String, dynamic> json) => Achieve(
    isDefault: safeToBool(json['is_default']),
    image: safeToString(json['image']),
    achieveUrl: safeToString(json['achieve_url']),
  );
}
