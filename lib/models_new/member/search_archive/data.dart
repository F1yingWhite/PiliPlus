import 'package:PiliPlus/models_new/member/search_archive/list.dart';
import 'package:PiliPlus/models_new/member/search_archive/page.dart';

class SearchArchiveData {
  SearchArchiveList? list;
  Page? page;

  SearchArchiveData({
    this.list,
    this.page,
  });

  factory SearchArchiveData.fromJson(Map<String, dynamic> json) =>
      SearchArchiveData(
        list: json['list'] is Map<String, dynamic>
            ? SearchArchiveList.fromJson(json['list'] as Map<String, dynamic>)
            : null,
        page: json['page'] is Map<String, dynamic>
            ? Page.fromJson(json['page'] as Map<String, dynamic>)
            : null,
      );
}
