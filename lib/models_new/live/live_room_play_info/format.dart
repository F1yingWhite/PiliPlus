import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';

class Format {
  String? formatName;
  List<CodecItem> codec;

  Format({
    this.formatName,
    required this.codec,
  });

  factory Format.fromJson(
    Map<String, dynamic> json,
    List<LiveQuality>? liveQn,
  ) => Format(
    formatName: json['format_name'] is String
        ? json['format_name'] as String
        : null,
    codec: json['codec'] is List
        ? (json['codec'] as List)
              .whereType<Map<String, dynamic>>()
              .map((e) => CodecItem.fromJson(e, liveQn))
              .toList()
        : <CodecItem>[],
  );
}
