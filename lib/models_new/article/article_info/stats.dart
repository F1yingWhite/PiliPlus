import 'package:PiliPlus/utils/parse_int.dart';

class Stats {
  int? favorite;
  int? like;
  int? reply;
  int? share;

  Stats({
    this.favorite,
    this.like,
    this.reply,
    this.share,
  });

  factory Stats.fromJson(Map<String, dynamic> json) => Stats(
    favorite: safeToInt(json['favorite']),
    like: safeToInt(json['like']),
    reply: safeToInt(json['reply']),
    share: safeToInt(json['share']),
  );
}
