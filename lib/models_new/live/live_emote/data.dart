import 'package:PiliPlus/models_new/live/live_emote/datum.dart';

class LiveEmoteData {
  List<LiveEmoteDatum>? data;

  LiveEmoteData({this.data});

  factory LiveEmoteData.fromJson(Map<String, dynamic> json) => LiveEmoteData(
    data: json['data'] is List
        ? (json['data'] as List)
              .whereType<Map<String, dynamic>>()
              .map(LiveEmoteDatum.fromJson)
              .toList()
        : null,
  );
}
