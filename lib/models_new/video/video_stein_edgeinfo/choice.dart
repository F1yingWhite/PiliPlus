import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class Choice extends BaseEpisodeItem {
  String? option;

  Choice({
    super.id,
    super.cid,
    this.option,
  });

  factory Choice.fromJson(Map<String, dynamic> json) => Choice(
    id: safeToInt(json['id']),
    cid: safeToInt(json['cid']),
    option: safeToString(json['option']),
  );
}
