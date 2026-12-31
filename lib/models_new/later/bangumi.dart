import 'package:PiliPlus/models_new/later/season.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class Bangumi {
  int? epId;
  Season? season;

  Bangumi({
    this.epId,
    this.season,
  });

  factory Bangumi.fromJson(Map<String, dynamic> json) => Bangumi(
    epId: safeToInt(json['ep_id']),
    season: json['season'] is Map<String, dynamic>
        ? Season.fromJson(json['season'] as Map<String, dynamic>)
        : null,
  );
}
