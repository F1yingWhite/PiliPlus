import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class VideoShotData {
  String? pvdata;
  int imgXLen;
  int imgYLen;
  double imgXSize;
  double imgYSize;
  late final int totalPerImage = imgXLen * imgYLen;
  List<String> image;
  List<int> index;

  VideoShotData({
    this.pvdata,
    required this.imgXLen,
    required this.imgYLen,
    required this.imgXSize,
    required this.imgYSize,
    required this.image,
    required this.index,
  });

  factory VideoShotData.fromJson(Map<String, dynamic> json) {
    final rawImgXLen = json["img_x_len"];
    final rawImgYLen = json["img_y_len"];
    final rawImgXSize = json["img_x_size"];
    final rawImgYSize = json["img_y_size"];
    return VideoShotData(
      pvdata: json["pvdata"] is String ? json["pvdata"] as String : null,
      imgXLen: rawImgXLen is num && !rawImgXLen.isFinite
          ? 0
          : (safeToInt(rawImgXLen) ?? 0),
      imgYLen: rawImgYLen is num && !rawImgYLen.isFinite
          ? 0
          : (safeToInt(rawImgYLen) ?? 0),
      imgXSize: rawImgXSize is num && rawImgXSize.isFinite
          ? rawImgXSize.toDouble()
          : 0.0,
      imgYSize: rawImgYSize is num && rawImgYSize.isFinite
          ? rawImgYSize.toDouble()
          : 0.0,
      image: json["image"] is List
          ? (json["image"] as List)
                .whereType<String>()
                .map((e) => e.http2https)
                .toList()
          : <String>[],
      index: json["index"] is List
          ? (json["index"] as List)
                .whereType<num>()
                .where((e) => e.isFinite)
                .map((e) => e.toInt())
                .toList()
          : <int>[],
    );
  }
}
