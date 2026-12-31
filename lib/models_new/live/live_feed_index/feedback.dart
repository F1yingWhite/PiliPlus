import 'package:PiliPlus/utils/parse_int.dart';

class Feedback {
  Feedback({
    this.title,
    this.subtitle,
    this.type,
    this.reasons,
  });

  final String? title;
  final String? subtitle;
  final String? type;
  final List<Reason>? reasons;

  factory Feedback.fromJson(Map<String, dynamic> json) {
    return Feedback(
      title: json['title'] is String ? json['title'] as String : null,
      subtitle: json['subtitle'] is String ? json['subtitle'] as String : null,
      type: json['type'] is String ? json['type'] as String : null,
      reasons: json['reasons'] is List
          ? (json['reasons'] as List)
                .whereType<Map<String, dynamic>>()
                .map(Reason.fromJson)
                .toList()
          : null,
    );
  }
}

class Reason {
  Reason({
    this.id,
    this.name,
    this.idType,
    this.reasonId,
  });

  final int? id;
  final String? name;
  final String? idType;
  final int? reasonId;

  factory Reason.fromJson(Map<String, dynamic> json) {
    return Reason(
      id: safeToInt(json['id']),
      name: json['name'] is String ? json['name'] as String : null,
      idType: json['id_type'] is String ? json['id_type'] as String : null,
      reasonId: safeToInt(json['reason_id']),
    );
  }
}
