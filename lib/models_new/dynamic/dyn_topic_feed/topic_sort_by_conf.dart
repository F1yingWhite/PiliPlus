import 'package:PiliPlus/models_new/dynamic/dyn_topic_feed/all_sort_by.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class TopicSortByConf {
  List<AllSortBy>? allSortBy;
  int? showSortBy;

  TopicSortByConf({this.allSortBy, this.showSortBy});

  factory TopicSortByConf.fromJson(Map<String, dynamic> json) {
    return TopicSortByConf(
      allSortBy: json['all_sort_by'] is List
          ? (json['all_sort_by'] as List)
                .whereType<Map<String, dynamic>>()
                .map(AllSortBy.fromJson)
                .toList()
          : null,
      showSortBy: safeToInt(json['show_sort_by']),
    );
  }
}
