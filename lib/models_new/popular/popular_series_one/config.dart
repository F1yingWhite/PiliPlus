import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class PopularSeriesConfig {
  String? name;
  String? label;
  int? mediaId;

  PopularSeriesConfig({
    this.name,
    this.label,
    this.mediaId,
  });

  factory PopularSeriesConfig.fromJson(Map<String, dynamic> json) =>
      PopularSeriesConfig(
        name: safeToString(json['name']),
        label: safeToString(json['label']),
        mediaId: safeToInt(json['media_id']),
      );
}
