import 'package:PiliPlus/models_new/bubble/sort_item.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class SortInfo {
  bool? showSort;
  List<SortItem>? sortItems;
  int? curSortType;

  SortInfo({
    this.showSort,
    this.sortItems,
    this.curSortType,
  });

  factory SortInfo.fromJson(Map<String, dynamic> json) => SortInfo(
    showSort: safeToBool(json['show_sort']),
    sortItems: json['sort_items'] is List
        ? (json['sort_items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SortItem.fromJson)
              .toList()
        : null,
    curSortType: safeToInt(json['cur_sort_type']),
  );
}
