import 'package:PiliPlus/utils/parse_int.dart';

class LevelInfo {
  int? currentLevel;
  int? identity;

  LevelInfo({
    this.currentLevel,
    this.identity,
  });

  factory LevelInfo.fromJson(Map<String, dynamic> json) => LevelInfo(
    currentLevel: safeToInt(json['current_level']),
    identity: safeToInt(json['identity']),
  );
}
