import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Avatar extends Owner {
  Pendant? pendant;
  BaseOfficialVerify? officialVerify;
  Vip? vip;

  Avatar.fromJson(Map<String, dynamic> json) : super.fromJson(json) {
    if (json['pendant'] is Map<String, dynamic>) {
      pendant = Pendant.fromJson(json['pendant']);
    }
    if (json['official_verify'] is Map<String, dynamic>) {
      officialVerify = BaseOfficialVerify.fromJson(json['official_verify']);
    }
    if (json['vip'] is Map<String, dynamic>) {
      vip = Vip.fromJson(json['vip']);
    }
  }
}

class Pendant {
  String? image;

  Pendant.fromJson(Map<String, dynamic> json) {
    image = safeToString(json['image']);
  }
}

class BaseOfficialVerify {
  int? type;
  String? desc;

  BaseOfficialVerify.fromJson(Map<String, dynamic> json) {
    type = safeToInt(json['type']);
    desc = safeToString(json['desc']);
  }
}

class Vip {
  int? type;
  late int status;
  Label? label;

  Vip.fromJson(Map<String, dynamic> json) {
    type = safeToInt(json['type']) ?? safeToInt(json['vipType']);
    status = safeToInt(json['status']) ?? safeToInt(json['vipStatus']) ?? 0;
    if (json['label'] is Map<String, dynamic>) {
      label = Label.fromJson(json['label']);
    }
  }
}

class Label {
  String? text;

  Label.fromJson(Map<String, dynamic> json) {
    text = safeToString(json['text']);
  }
}
