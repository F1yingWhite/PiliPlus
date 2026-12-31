import 'package:PiliPlus/models_new/live/live_feed_index/card_list.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class LiveIndexData {
  List<LiveCardList>? cardList;
  int? hasMore;
  LiveCardList? followItem;
  LiveCardList? areaItem;

  LiveIndexData({
    this.cardList,
    this.hasMore,
  });

  LiveIndexData.fromJson(Map<String, dynamic> json) {
    if (json['card_list'] case final List list when list.isNotEmpty) {
      // banner_v2
      // my_idol_v1
      // area_entrance_v3
      // small_card_v1
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        switch (item['card_type']) {
          case 'my_idol_v1':
            followItem = LiveCardList.fromJson(item);
            break;
          case 'area_entrance_v3':
            areaItem = LiveCardList.fromJson(item);
            break;
          case 'small_card_v1':
            final cardData = item['card_data'];
            final smallCard = cardData is Map
                ? cardData['small_card_v1']
                : null;
            final mid = smallCard is Map ? smallCard['uid'] : null;
            if (GlobalData().blackMids.contains(mid)) continue;
            (cardList ??= <LiveCardList>[]).add(LiveCardList.fromJson(item));
            break;
        }
      }
    }
    areaItem ??= LiveCardList.kAreaEntrance;
    hasMore = safeToInt(json['has_more']);
  }
}
