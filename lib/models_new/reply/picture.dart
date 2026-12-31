import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ReplyPicture {
  String? imgSrc;
  int? imgWidth;
  int? imgHeight;
  double? imgSize;
  String? topRightIcon;
  bool? playGifThumbnail;

  ReplyPicture({
    this.imgSrc,
    this.imgWidth,
    this.imgHeight,
    this.imgSize,
    this.topRightIcon,
    this.playGifThumbnail,
  });

  factory ReplyPicture.fromJson(Map<String, dynamic> json) {
    final rawImgSize = json['img_size'];
    final imgSize = switch (rawImgSize) {
      num _ when rawImgSize.isFinite => rawImgSize.toDouble(),
      String _ => switch (double.tryParse(rawImgSize)) {
        final parsed? when parsed.isFinite => parsed,
        _ => null,
      },
      _ => null,
    };
    return ReplyPicture(
      imgSrc: json['img_src'] is String ? json['img_src'] as String : null,
      imgWidth: safeToInt(json['img_width']),
      imgHeight: safeToInt(json['img_height']),
      imgSize: imgSize,
      topRightIcon: json['top_right_icon'] is String
          ? json['top_right_icon'] as String
          : null,
      playGifThumbnail: json['play_gif_thumbnail'] is String
          ? null
          : safeToBool(json['play_gif_thumbnail']),
    );
  }
}
