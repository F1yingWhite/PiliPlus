import 'package:PiliPlus/utils/parse_string.dart';

class Meta {
  String? author;
  String? timeText;
  String? replyCount;
  String? viewStat;

  Meta({
    this.author,
    this.timeText,
    this.replyCount,
    this.viewStat,
  });

  factory Meta.fromJson(Map<String, dynamic> json) => Meta(
    author: safeToString(json['author']),
    timeText: safeToString(json['time_text']),
    replyCount: safeToString(json['reply_count']),
    viewStat: safeToString(json['view_stat']),
  );
}
