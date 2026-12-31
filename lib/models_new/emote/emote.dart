import 'package:PiliPlus/models_new/emote/meta.dart';

class Emote {
  String? text;
  String? url;
  Meta? meta;

  Emote({
    this.text,
    this.url,
    this.meta,
  });

  factory Emote.fromJson(Map<String, dynamic> json) => Emote(
    text: json['text'] is String ? json['text'] as String : null,
    url: json['url'] is String ? json['url'] as String : null,
    meta: json['meta'] is Map<String, dynamic>
        ? Meta.fromJson(json['meta'] as Map<String, dynamic>)
        : null,
  );
}
