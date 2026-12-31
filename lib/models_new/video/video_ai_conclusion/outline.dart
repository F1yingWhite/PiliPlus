import 'package:PiliPlus/models_new/video/video_ai_conclusion/part_outline.dart';

class Outline {
  String? title;
  List<PartOutline>? partOutline;

  Outline({this.title, this.partOutline});

  factory Outline.fromJson(Map<String, dynamic> json) => Outline(
    title: json['title'] is String ? json['title'] as String : null,
    partOutline: json['part_outline'] is List
        ? (json['part_outline'] as List)
              .whereType<Map<String, dynamic>>()
              .map(PartOutline.fromJson)
              .toList()
        : null,
  );
}
