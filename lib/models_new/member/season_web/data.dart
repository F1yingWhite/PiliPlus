import 'package:PiliPlus/models_new/member/season_web/archive.dart';
import 'package:PiliPlus/models_new/member/season_web/page.dart';

class SeasonWebData {
  List<SeasonArchive>? archives;
  Page? page;

  SeasonWebData({this.archives, this.page});

  factory SeasonWebData.fromJson(Map<String, dynamic> json) => SeasonWebData(
    archives: json['archives'] is List
        ? (json['archives'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SeasonArchive.fromJson)
              .toList()
        : null,
    page: json['page'] is Map<String, dynamic>
        ? Page.fromJson(json['page'] as Map<String, dynamic>)
        : null,
  );
}
