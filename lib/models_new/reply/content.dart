import 'package:PiliPlus/models_new/reply/picture.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class ReplyContent {
  String? message;
  List<dynamic>? members;
  Map? jumpUrl;
  int? maxLine;
  List<ReplyPicture>? pictures;
  double? pictureScale;

  ReplyContent({
    this.message,
    this.members,
    this.jumpUrl,
    this.maxLine,
    this.pictures,
    this.pictureScale,
  });

  factory ReplyContent.fromJson(Map<String, dynamic> json) {
    final rawPictureScale = json['picture_scale'];
    return ReplyContent(
      message: json['message'] is String ? json['message'] as String : null,
      members: json['members'] is List ? json['members'] as List<dynamic> : null,
      jumpUrl: json['jump_url'] is Map ? json['jump_url'] as Map : null,
      maxLine: safeToInt(json['max_line']),
      pictures: json['pictures'] is List
          ? (json['pictures'] as List)
                .whereType<Map<String, dynamic>>()
                .map(ReplyPicture.fromJson)
                .toList()
          : null,
      pictureScale: rawPictureScale is num && rawPictureScale.isFinite
          ? rawPictureScale.toDouble()
          : null,
    );
  }
}
