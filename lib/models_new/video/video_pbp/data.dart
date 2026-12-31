import 'package:PiliPlus/utils/parse_int.dart';

class PbpData {
  int? stepSec;
  Events? events;

  PbpData({
    this.stepSec,
    this.events,
  });

  factory PbpData.fromJson(Map<String, dynamic> json) {
    final rawStepSec = json["step_sec"];
    return PbpData(
      stepSec: rawStepSec is num && !rawStepSec.isFinite
          ? null
          : safeToInt(rawStepSec),
      events: json["events"] is Map<String, dynamic>
          ? Events.fromJson(json["events"] as Map<String, dynamic>)
          : null,
    );
  }
}

class Events {
  List<double>? eDefault;

  Events({
    this.eDefault,
  });

  factory Events.fromJson(Map<String, dynamic> json) => Events(
    eDefault: json["default"] is List
        ? (json["default"] as List)
              .whereType<num>()
              .where((e) => e.isFinite)
              .map((e) => e.toDouble())
              .toList()
        : null,
  );
}
