import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class SeasonArchive extends HorizontalVideoModel {
  SeasonArchive.fromJson(Map<String, dynamic> json) {
    aid = safeToInt(json['aid']);
    bvid = safeToString(json['bvid']);
    cover = safeToString(json['pic']);
    title = safeToString(json['title']) ?? '';
    pubdate = safeToInt(json['pubdate']);
    duration = safeToInt(json['duration']) ?? -1;
    stat = json['stat'] is Map<String, dynamic>
        ? ArchiveStat.fromJson(json['stat'] as Map<String, dynamic>)
        : ArchiveStat.fromJson(const {});
    owner = ArchiveOwner.fromJson(json);
  }
}

class ArchiveOwner extends BaseOwner {
  ArchiveOwner.fromJson(Map<String, dynamic> json) {
    mid = safeToInt(json['upMid']);
    name = '';
  }
}

class ArchiveStat extends BaseStat {
  ArchiveStat.fromJson(Map<String, dynamic> json) {
    view = safeToInt(json['view']);
    danmu = safeToInt(json['danmaku']);
  }
}
