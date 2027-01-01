import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Cover {
  String? url;
  num? width;
  num? height;

  bool get isCacheWidth =>
      width != null && height != null ? width! <= height! : true;

  Cover({
    this.url,
    this.width,
    this.height,
  });

  factory Cover.fromJson(Map<String, dynamic> json) => Cover(
    url: safeToString(json['url']),
    width: safeToNum(json['width']),
    height: safeToNum(json['height']),
  );
}
