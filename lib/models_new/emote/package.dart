import 'package:PiliPlus/models_new/emote/emote.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Package {
  String? url;
  int? type;
  List<Emote>? emote;

  Package({
    this.url,
    this.type,
    this.emote,
  });

  factory Package.fromJson(Map<String, dynamic> json) => Package(
    url: json['url'] is String ? json['url'] as String : null,
    type: safeToInt(json['type']),
    emote: json['emote'] is List
        ? (json['emote'] as List)
              .whereType<Map<String, dynamic>>()
              .map(Emote.fromJson)
              .toList()
        : null,
  );
}
