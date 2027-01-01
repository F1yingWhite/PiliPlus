import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class SpaceSsMeta {
  String? cover;
  String? name;
  int? ptime;
  int? total;
  dynamic seasonId;
  dynamic seriesId;

  SpaceSsMeta({
    this.cover,
    this.name,
    this.ptime,
    this.total,
    this.seasonId,
    this.seriesId,
  });

  factory SpaceSsMeta.fromJson(Map<String, dynamic> json) => SpaceSsMeta(
    cover: safeToString(json["cover"]),
    name: safeToString(json["name"]),
    ptime: safeToInt(json["ptime"]),
    total: safeToInt(json["total"]),
    seasonId: json["season_id"],
    seriesId: json["series_id"],
  );
}
