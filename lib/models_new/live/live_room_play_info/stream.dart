import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/format.dart';

class Stream {
  String? protocolName;
  List<Format> format;

  Stream({this.protocolName, required this.format});

  factory Stream.fromJson(
    Map<String, dynamic> json,
    List<LiveQuality>? liveQn,
  ) => Stream(
    protocolName: json['protocol_name'] is String
        ? json['protocol_name'] as String
        : null,
    format: json['format'] is List
        ? (json['format'] as List)
              .whereType<Map<String, dynamic>>()
              .map((e) => Format.fromJson(e, liveQn))
              .toList()
        : <Format>[],
  );
}
