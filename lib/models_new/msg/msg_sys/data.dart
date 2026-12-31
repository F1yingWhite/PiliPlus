import 'dart:convert';

import 'package:PiliPlus/utils/parse_int.dart';

class MsgSysItem {
  int? id;
  int? cursor;
  String? title;
  String? content;
  String? timeAt;

  MsgSysItem({
    this.id,
    this.cursor,
    this.title,
    this.content,
    this.timeAt,
  });

  MsgSysItem.fromJson(Map<String, dynamic> json) {
    id = safeToInt(json['id']);
    cursor = safeToInt(json['cursor']);
    title = json['title'] is String ? json['title'] as String : null;
    final rawContent = json['content'];
    if (rawContent is String) {
      content = rawContent;
      try {
        final decoded = jsonDecode(rawContent);
        if (decoded is Map<String, dynamic> && decoded['web'] is String) {
          content = decoded['web'] as String;
        }
      } catch (_) {}
    }
    timeAt = json['time_at'] is String ? json['time_at'] as String : null;
  }
}
