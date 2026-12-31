import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models/model_video.dart';

class SeasonArchive extends HorizontalVideoModel {
  SeasonArchive.fromJson(Map<String, dynamic> json) {
    aid = json['aid'] as int?;
    bvid = json['bvid'] as String?;
    cover = json['pic'] as String?;
    title = json['title'] as String? ?? '';
    pubdate = json['pubdate'] as int?;
    duration = (json['duration'] as int?) ?? -1;
    stat = json['stat'] is Map<String, dynamic>
        ? ArchiveStat.fromJson(json['stat'] as Map<String, dynamic>)
        : ArchiveStat.fromJson(const {});
    owner = ArchiveOwner.fromJson(json);
  }
}

class ArchiveOwner extends BaseOwner {
  ArchiveOwner.fromJson(Map<String, dynamic> json) {
    mid = json['upMid'] as int?;
    name = '';
  }
}

class ArchiveStat extends BaseStat {
  ArchiveStat.fromJson(Map<String, dynamic> json) {
    view = json['view'] as int?;
    danmu = json['danmaku'] as int?;
  }
}
