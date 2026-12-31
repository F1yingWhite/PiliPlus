import 'package:PiliPlus/models_new/search/search_trending/list.dart';

class SearchRcmdData {
  List<SearchTrendingItemModel>? list;

  SearchRcmdData({this.list});

  factory SearchRcmdData.fromJson(Map<String, dynamic> json) => SearchRcmdData(
    list: json['list'] is List
        ? (json['list'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SearchTrendingItemModel.fromJson)
              .toList()
        : null,
  );
}
