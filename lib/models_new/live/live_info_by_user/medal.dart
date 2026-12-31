import 'package:PiliPlus/models_new/live/live_medal_wall/uinfo_medal.dart';

class Medal {
  UinfoMedal? currShow;
  UinfoMedal? currWearedV2;
  UinfoMedal? lookupV2;
  bool hasMedal;

  Medal({
    this.currShow,
    this.currWearedV2,
    this.lookupV2,
    required this.hasMedal,
  });

  factory Medal.fromJson(Map<String, dynamic> json) => Medal(
    currShow: json['curr_show'] is Map<String, dynamic>
        ? UinfoMedal.fromJson(json['curr_show'] as Map<String, dynamic>)
        : null,
    currWearedV2: json['curr_weared_v2'] is Map<String, dynamic>
        ? UinfoMedal.fromJson(json['curr_weared_v2'] as Map<String, dynamic>)
        : null,
    lookupV2: json['lookup_v2'] is Map<String, dynamic>
        ? UinfoMedal.fromJson(json['lookup_v2'] as Map<String, dynamic>)
        : null,
    hasMedal: json['up_medal'] is Map<String, dynamic>,
  );
}
