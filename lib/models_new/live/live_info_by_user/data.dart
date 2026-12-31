import 'package:PiliPlus/models_new/live/live_info_by_user/medal.dart';
import 'package:PiliPlus/models_new/live/live_info_by_user/shield_info.dart';

class LiveInfoByUserData {
  ShieldInfo? shieldInfo;
  Medal? medal;

  LiveInfoByUserData({
    this.shieldInfo,
    this.medal,
  });

  factory LiveInfoByUserData.fromJson(Map<String, dynamic> json) =>
      LiveInfoByUserData(
        shieldInfo: json['shield_info'] is Map<String, dynamic>
            ? ShieldInfo.fromJson(json['shield_info'] as Map<String, dynamic>)
            : null,
        medal: json['medal'] is Map<String, dynamic>
            ? Medal.fromJson(json['medal'] as Map<String, dynamic>)
            : null,
      );
}
