import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/stream.dart';

class Playurl {
  late List<Stream> stream;

  Playurl({
    required this.stream,
  });

  Playurl.fromJson(Map<String, dynamic> json) {
    final liveQn = json['g_qn_desc'] is List
        ? (json['g_qn_desc'] as List)
              .whereType<Map<String, dynamic>>()
              .map(LiveQuality.fromJson)
              .toList()
        : null;
    stream = json['stream'] is List
        ? (json['stream'] as List)
              .whereType<Map<String, dynamic>>()
              .map((e) => Stream.fromJson(e, liveQn))
              .toList()
        : <Stream>[];
  }
}
