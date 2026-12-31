import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Top {
  List<TopImage>? imgUrls;

  Top({this.imgUrls});

  Top.fromJson(Map<String, dynamic> json) {
    imgUrls = json['result'] is List
        ? (json['result'] as List)
              .whereType<Map<String, dynamic>>()
              .map(TopImage.fromJson)
              .toList()
        : null;
  }
}

class TopImage {
  String? _defaultImage;
  late final String fullCover;
  String get header => _defaultImage ?? fullCover;
  late final double dy;
  TopTitle? title;

  @pragma('vm:notify-debugger-on-exception')
  TopImage.fromJson(Map<String, dynamic> json) {
    final item = json['item'];
    final img = item is Map ? item['image'] : null;
    title = json['title'] is Map<String, dynamic>
        ? TopTitle.fromJson(json['title'] as Map<String, dynamic>)
        : null;
    _defaultImage = nonNullOrEmptyString(
      img is Map && img['default_image'] is String
          ? img['default_image'] as String
          : null,
    );
    fullCover = json['cover'] is String ? json['cover'] as String : '';
    double dy = 0;
    try {
      final image = img is Map
          ? img
          : (item is Map && item['animation'] is Map
                ? item['animation'] as Map
                : null);
      if (image != null) {
        if (image['location'] case String locStr when locStr.isNotEmpty) {
          final location = locStr
              .split('-')
              .skip(1)
              .take(2)
              .map(num.parse)
              .toList();
          if (location.length == 2) {
            final height = image['height'];
            if (height is num && height.isFinite && height > 0) {
              final start = location[0];
              final end = location[1];
              final candidate = (start + end) / height - 1;
              if (candidate.isFinite) {
                dy = candidate;
              }
            }
          }
        }
      }
    } catch (_) {}
    this.dy = dy;
  }
}

class TopTitle {
  String? title;
  String? subTitle;
  SubTitleColorFormat? subTitleColorFormat;

  TopTitle({
    this.title,
    this.subTitle,
    this.subTitleColorFormat,
  });

  factory TopTitle.fromJson(Map<String, dynamic> json) => TopTitle(
    title: json["title"] is String ? json["title"] as String : null,
    subTitle: json["sub_title"] is String ? json["sub_title"] as String : null,
    subTitleColorFormat: json["sub_title_color_format"] is Map<String, dynamic>
        ? SubTitleColorFormat.fromJson(
            json["sub_title_color_format"] as Map<String, dynamic>,
          )
        : null,
  );
}

class SubTitleColorFormat {
  List<String>? colors;

  SubTitleColorFormat({
    this.colors,
  });

  factory SubTitleColorFormat.fromJson(Map<String, dynamic> json) =>
      SubTitleColorFormat(
        colors: json["colors"] is List
            ? (json["colors"] as List).fromCast<String>()
            : null,
      );
}
