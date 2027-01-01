import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class VideoTagItem {
  int? tagId;
  String? tagName;
  String? tagType;
  String? musicId;

  VideoTagItem({
    this.tagId,
    this.tagName,
    this.tagType,
    this.musicId,
  });

  factory VideoTagItem.fromJson(Map<String, dynamic> json) => VideoTagItem(
    tagId: safeToInt(json["tag_id"]),
    tagName: safeToString(json["tag_name"]),
    tagType: safeToString(json["tag_type"]),
    musicId: safeToString(json["music_id"]),
  );
}
