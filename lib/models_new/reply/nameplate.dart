import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Nameplate {
  int? nid;
  String? name;
  String? image;
  String? imageSmall;
  String? level;
  String? condition;

  Nameplate({
    this.nid,
    this.name,
    this.image,
    this.imageSmall,
    this.level,
    this.condition,
  });

  factory Nameplate.fromJson(Map<String, dynamic> json) => Nameplate(
    nid: safeToInt(json['nid']),
    name: safeToString(json['name']),
    image: safeToString(json['image']),
    imageSmall: safeToString(json['image_small']),
    level: safeToString(json['level']),
    condition: safeToString(json['condition']),
  );
}
