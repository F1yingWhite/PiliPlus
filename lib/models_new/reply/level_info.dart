import 'package:PiliPlus/utils/parse_int.dart';

class LevelInfo {
  int? currentLevel;
  int? currentMin;
  int? currentExp;
  int? nextExp;

  LevelInfo({
    this.currentLevel,
    this.currentMin,
    this.currentExp,
    this.nextExp,
  });

  factory LevelInfo.fromJson(Map<String, dynamic> json) => LevelInfo(
    currentLevel: safeToInt(json['current_level']),
    currentMin: safeToInt(json['current_min']),
    currentExp: safeToInt(json['current_exp']),
    nextExp: safeToInt(json['next_exp']),
  );
}
