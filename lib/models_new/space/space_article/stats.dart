import 'package:PiliPlus/utils/parse_int.dart';

class Stats {
  int? view;
  int? reply;

  Stats({
    this.view,
    this.reply,
  });

  factory Stats.fromJson(Map<String, dynamic> json) => Stats(
    view: safeToInt(json['view']),
    reply: safeToInt(json['reply']),
  );
}
