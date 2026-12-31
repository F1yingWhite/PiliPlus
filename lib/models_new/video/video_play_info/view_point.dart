import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ViewPoint {
  int? type;
  int? from;
  int? to;
  String? content;
  String? imgUrl;

  ViewPoint({
    this.type,
    this.from,
    this.to,
    this.content,
    this.imgUrl,
  });

  factory ViewPoint.fromJson(Map<String, dynamic> json) => ViewPoint(
    type: safeToInt(json["type"]),
    from: safeToInt(json["from"]),
    to: safeToInt(json["to"]),
    content: json["content"] is String ? json["content"] as String : null,
    imgUrl: json["imgUrl"] is String ? json["imgUrl"] as String : null,
  );

  static List<ViewPoint>? fromCache(dynamic viewPoints) {
    if (viewPoints is! List) return null;
    try {
      return viewPoints
          .whereType<Map<String, dynamic>>()
          .map(ViewPoint.fromJson)
          .toList();
    } catch (_) {}
    return null;
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'from': from,
    'to': to,
    'content': content,
    'imgUrl': imgUrl,
  };

  ViewPointSegment toSegment(double duration) {
    final to = this.to;
    final end = to != null && duration.isFinite && duration > 0
        ? (to / duration).clamp(0.0, 1.0)
        : 0.0;
    return ViewPointSegment(
      end: end,
      title: content,
      url: imgUrl,
      from: from,
      to: to,
    );
  }
}
