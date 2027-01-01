import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class UploadBfsResData {
  String? imageUrl;
  int? imageWidth;
  int? imageHeight;
  double? imgSize;

  UploadBfsResData({
    this.imageUrl,
    this.imageWidth,
    this.imageHeight,
    this.imgSize,
  });

  factory UploadBfsResData.fromJson(Map<String, dynamic> json) =>
      UploadBfsResData(
        imageUrl: safeToString(json['image_url']),
        imageWidth: safeToInt(json['image_width']),
        imageHeight: safeToInt(json['image_height']),
        imgSize: safeToNum(json['img_size'])?.toDouble(),
      );
}
