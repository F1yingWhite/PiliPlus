import 'package:PiliPlus/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class PgcStat extends StatDetail {
  PgcStat.fromJson(Map<String, dynamic> json) {
    final rawCoins = json["coins"];
    if (rawCoins is num && rawCoins.isFinite) {
      coin = rawCoins;
    } else if (rawCoins is String) {
      final parsed = num.tryParse(rawCoins);
      coin = parsed != null && parsed.isFinite ? parsed : 0;
    } else {
      coin = 0;
    }
    danmaku = safeToInt(json["danmakus"]);
    favorite = safeToInt(json["favorite"]) ?? 0;
    like = safeToInt(json["likes"]) ?? 0;
    reply = safeToInt(json["reply"]);
    share = safeToInt(json["share"]);
    view = safeToInt(json["views"]);
  }
}
