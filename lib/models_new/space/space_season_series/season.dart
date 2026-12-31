import 'package:PiliPlus/models_new/space/space_season_series/meta.dart';

class SpaceSsModel {
  SpaceSsMeta? meta;

  SpaceSsModel({this.meta});

  factory SpaceSsModel.fromJson(Map<String, dynamic> json) => SpaceSsModel(
    meta: json["meta"] is Map<String, dynamic>
        ? SpaceSsMeta.fromJson(json["meta"] as Map<String, dynamic>)
        : null,
  );
}
