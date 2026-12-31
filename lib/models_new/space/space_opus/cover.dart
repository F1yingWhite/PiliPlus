import 'package:flutter/foundation.dart';

class Cover {
  String? url;
  late double ratio;

  Cover({required this.ratio});

  Cover.fromJson(Map<String, dynamic> json) {
    url = json['url'] as String?;
    final height = (json['height'] as num?)?.toInt();
    final width = (json['width'] as num?)?.toInt();
    if (height != null && width != null && height > 0 && width > 0) {
      ratio = clampDouble(height / width, 0.68, 2.7);
    } else {
      ratio = 1;
    }
  }
}
