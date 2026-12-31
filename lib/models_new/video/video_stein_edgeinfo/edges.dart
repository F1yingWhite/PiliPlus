import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/question.dart';

class Edges {
  List<Question>? questions;

  Edges({this.questions});

  factory Edges.fromJson(Map<String, dynamic> json) => Edges(
    questions: json['questions'] is List
        ? (json['questions'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Question.fromJson)
              .toList()
        : null,
  );
}
