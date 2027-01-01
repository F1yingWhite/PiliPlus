import 'package:PiliPlus/utils/parse_int.dart';

class MedalInfo {
  int? wearingStatus;

  MedalInfo({
    this.wearingStatus,
  });

  factory MedalInfo.fromJson(Map<String, dynamic> json) => MedalInfo(
    wearingStatus: safeToInt(json['wearing_status']),
  );
}
