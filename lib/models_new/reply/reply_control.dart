import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class ReplyControl {
  int? maxLine;
  String? timeDesc;
  String? bizScene;
  String? location;
  bool? isNoteV2;
  int? translationSwitch;

  ReplyControl({
    this.maxLine,
    this.timeDesc,
    this.bizScene,
    this.location,
    this.isNoteV2,
    this.translationSwitch,
  });

  factory ReplyControl.fromJson(Map<String, dynamic> json) => ReplyControl(
    maxLine: safeToInt(json['max_line']),
    timeDesc: safeToString(json['time_desc']),
    bizScene: safeToString(json['biz_scene']),
    location: safeToString(json['location']),
    isNoteV2: safeToBool(json['is_note_v2']),
    translationSwitch: safeToInt(json['translation_switch']),
  );
}
