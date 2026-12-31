import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';

class SubtitleInfo {
  List<Subtitle>? subtitles;

  SubtitleInfo.fromJson(Map<String, dynamic> json) {
    if (json['subtitles'] case final List list when list.isNotEmpty) {
      final parsed = list
          .whereType<Map<String, dynamic>>()
          .map(Subtitle.fromJson)
          .toList();
      if (parsed.isNotEmpty) {
        parsed.sort();
        subtitles = parsed;
      }
    }
  }
}
