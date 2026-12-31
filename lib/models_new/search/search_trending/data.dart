import 'package:PiliPlus/models_new/search/search_rcmd/data.dart';
import 'package:PiliPlus/models_new/search/search_trending/list.dart';

class SearchTrendingData extends SearchRcmdData {
  int topCount = 0;

  SearchTrendingData.fromJson(
    Map<String, dynamic> json, {
    bool needsTop = false,
  }) {
    list = json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SearchTrendingItemModel.fromJson)
              .toList()
        : null;
    if (needsTop) {
      final topList = json['top_list'] is List
          ? (json['top_list'] as List)
                .whereType<Map<String, dynamic>>()
                .map(SearchTrendingItemModel.fromJson)
                .toList()
          : null;
      topCount = topList?.length ?? 0;
      if (topList != null && topList.isNotEmpty) {
        if (list != null) {
          list!.insertAll(0, topList);
        } else {
          list = topList;
        }
      }
    }
  }
}
