import 'package:PiliPlus/models_new/space/space_season_series/page.dart';
import 'package:PiliPlus/models_new/space/space_season_series/season.dart';

class SpaceSsData {
  SpaceSsPage? page;
  List<SpaceSsModel>? seasonsList;
  List<SpaceSsModel>? seriesList;

  SpaceSsData({
    this.page,
    this.seasonsList,
    this.seriesList,
  });

  factory SpaceSsData.fromJson(Map<String, dynamic> json) => SpaceSsData(
    page: json["page"] is Map<String, dynamic>
        ? SpaceSsPage.fromJson(json["page"] as Map<String, dynamic>)
        : null,
    seasonsList: json["seasons_list"] is List
        ? (json["seasons_list"] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceSsModel.fromJson)
              .toList()
        : null,
    seriesList: json["series_list"] is List
        ? (json["series_list"] as List)
              .whereType<Map<String, dynamic>>()
              .map(SpaceSsModel.fromJson)
              .toList()
        : null,
  );
}
