import 'package:PiliPlus/utils/parse_int.dart';

class CntInfo {
  int? play;
  int? danmaku;

  CntInfo({
    this.play,

    this.danmaku,
  });

  factory CntInfo.fromJson(Map<String, dynamic> json) => CntInfo(
    play: safeToInt(json['play']),
    danmaku: safeToInt(json['danmaku']),
  );
}
