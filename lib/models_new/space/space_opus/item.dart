import 'package:PiliPlus/models_new/space/space_opus/cover.dart';
import 'package:PiliPlus/models_new/space/space_opus/stat.dart';

class SpaceOpusItemModel {
  String? content;
  String? opusId;
  Stat? stat;
  Cover? cover;

  SpaceOpusItemModel({
    this.content,
    this.opusId,
    this.stat,
    this.cover,
  });

  factory SpaceOpusItemModel.fromJson(Map<String, dynamic> json) =>
      SpaceOpusItemModel(
        content: json['content'] is String ? json['content'] as String : null,
        opusId: json['opus_id'] is String ? json['opus_id'] as String : null,
        stat: json['stat'] is Map<String, dynamic>
            ? Stat.fromJson(json['stat'] as Map<String, dynamic>)
            : null,
        cover: json['cover'] is Map<String, dynamic>
            ? Cover.fromJson(json['cover'] as Map<String, dynamic>)
            : null,
      );
}
