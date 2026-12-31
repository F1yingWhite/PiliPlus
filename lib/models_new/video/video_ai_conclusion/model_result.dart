import 'package:PiliPlus/models_new/video/video_ai_conclusion/outline.dart';

class AiConclusionResult {
  String? summary;
  List<Outline>? outline;

  AiConclusionResult({
    this.summary,
    this.outline,
  });

  factory AiConclusionResult.fromJson(Map<String, dynamic> json) =>
      AiConclusionResult(
        summary: json['summary'] is String ? json['summary'] as String : null,
        outline: json['outline'] is List
            ? (json['outline'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(Outline.fromJson)
                  .toList()
            : null,
      );
}
