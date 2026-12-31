import 'package:PiliPlus/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class VideoStat extends StatDetail {
  VideoStat.fromJson(Map<String, dynamic> json) {
    view = safeToInt(json['view']);
    danmaku = safeToInt(json['danmaku']);
    reply = safeToInt(json['reply']);
    favorite = safeToInt(json['favorite']) ?? 0;
    final rawCoin = json['coin'];
    coin = switch (rawCoin) {
      num _ when rawCoin.isFinite => rawCoin,
      String _ => switch (num.tryParse(rawCoin)) {
        final parsed? when parsed.isFinite => parsed,
        _ => 0,
      },
      _ => 0,
    };
    share = safeToInt(json['share']);
    like = safeToInt(json['like']) ?? 0;
  }
}
