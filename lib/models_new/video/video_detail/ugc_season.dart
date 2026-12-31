import 'package:PiliPlus/models_new/video/video_detail/section.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class UgcSeason {
  int? id;
  String? title;
  String? cover;
  int? mid;
  List<SectionItem>? sections;

  UgcSeason({
    this.id,
    this.title,
    this.cover,
    this.mid,
    this.sections,
  });

  factory UgcSeason.fromJson(Map<String, dynamic> json) => UgcSeason(
    id: safeToInt(json['id']),
    title: json['title'] is String ? json['title'] as String : null,
    cover: json['cover'] is String ? json['cover'] as String : null,
    mid: safeToInt(json['mid']),
    sections: json['sections'] is List
        ? (json['sections'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SectionItem.fromJson)
              .toList()
        : null,
  );
}
