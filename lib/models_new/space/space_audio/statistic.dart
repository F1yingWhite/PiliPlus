import 'package:PiliPlus/utils/parse_int.dart';

class Statistic {
  int? play;
  int? comment;

  Statistic({this.play, this.comment});

  factory Statistic.fromJson(Map<String, dynamic> json) => Statistic(
    play: safeToInt(json['play']),
    comment: safeToInt(json['comment']),
  );
}
