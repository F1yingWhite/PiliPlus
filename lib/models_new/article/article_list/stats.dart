import 'package:PiliPlus/utils/parse_int.dart';

class Stats {
  int? view;
  int? like;
  int? reply;

  Stats({
    this.view,
    this.like,
    this.reply,
  });

  factory Stats.fromJson(Map<String, dynamic> json) => Stats(
    view: safeToInt(json['view']),
    like: safeToInt(json['like']),
    reply: safeToInt(json['reply']),
  );
}
