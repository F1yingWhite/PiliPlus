import 'package:PiliPlus/models_new/upower_rank/level_info.dart';
import 'package:PiliPlus/models_new/upower_rank/rank_info.dart';
import 'package:PiliPlus/utils/parse_int.dart';

class UpowerRankData {
  List<UpowerRankInfo>? rankInfo;
  int? privilegeType;
  List<int>? tabs;
  List<LevelInfo>? levelInfo;

  UpowerRankData({
    this.rankInfo,
    this.privilegeType,
    this.tabs,
    this.levelInfo,
  });

  factory UpowerRankData.fromJson(Map<String, dynamic> json) => UpowerRankData(
    rankInfo: json['rank_info'] is List
        ? (json['rank_info'] as List)
              .whereType<Map<String, dynamic>>()
              .map(UpowerRankInfo.fromJson)
              .toList()
        : null,
    privilegeType: safeToInt(json['privilege_type']),
    tabs: json['tabs'] is List
        ? (json['tabs'] as List).map(safeToInt).whereType<int>().toList()
        : null,
    levelInfo: json['level_info'] is List
        ? (json['level_info'] as List)
              .whereType<Map<String, dynamic>>()
              .map(LevelInfo.fromJson)
              .toList()
        : null,
  );
}
