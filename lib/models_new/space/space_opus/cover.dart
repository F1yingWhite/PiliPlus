import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:flutter/foundation.dart';

class Cover {
  String? url;
  late double ratio;

  Cover({required this.ratio});

  Cover.fromJson(Map<String, dynamic> json) {
    url = safeToString(json['url']);
    final height = safeToInt(json['height']);
    final width = safeToInt(json['width']);
    if (height != null && width != null && height > 0 && width > 0) {
      ratio = clampDouble(height / width, 0.68, 2.7);
    } else {
      ratio = 1;
    }
  }
}
