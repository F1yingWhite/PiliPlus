import 'package:PiliPlus/models_new/member/search_archive/slist.dart';
import 'package:PiliPlus/models_new/member/search_archive/vlist.dart';

class SearchArchiveList {
  List<ListTag>? tags;
  List<VListItemModel>? vlist;

  SearchArchiveList.fromJson(Map<String, dynamic> json) {
    vlist = json['vlist'] is List
        ? (json['vlist'] as List)
              .whereType<Map<String, dynamic>>()
              .map(VListItemModel.fromJson)
              .toList()
        : null;
    tags = json['slist'] is List
        ? (json['slist'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ListTag.fromJson)
              .toList()
        : null;
    if (json['tlist'] case Map<String, dynamic> tlist) {
      tlist.forEach((k, v) {
        if (k == '196' && v is Map<String, dynamic>) {
          (tags ??= []).add(ListTag.fromJson(v));
          return;
        }
      });
    }
  }
}
