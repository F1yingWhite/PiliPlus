import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/video/video_detail/argue_info.dart';
import 'package:PiliPlus/models_new/video/video_detail/desc_v2.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_detail/rights.dart';
import 'package:PiliPlus/models_new/video/video_detail/staff.dart';
import 'package:PiliPlus/models_new/video/video_detail/stat.dart';
import 'package:PiliPlus/models_new/video/video_detail/ugc_season.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';

class VideoDetailData {
  String? bvid;
  int? aid;
  int? videos;
  int? copyright;
  String? pic;
  String? title;
  int? pubdate;
  int? ctime;
  String? desc;
  List<DescV2>? descV2;
  int? duration;
  Rights? rights;
  Owner? owner;
  VideoStat? stat;
  ArgueInfo? argueInfo;
  int? cid;
  Dimension? dimension;
  int? seasonId;
  bool? isUpowerExclusive;
  List<Part>? pages;
  UgcSeason? ugcSeason;
  List<Staff>? staff;
  String? redirectUrl;
  bool isPageReversed = false;

  bool get hasSeason => ugcSeason != null;

  bool get hasParts => pages != null && pages!.length > 1;

  bool get hasSeasonOrParts => hasSeason || hasParts;

  SeasonInfo? seasonInfo(int index) {
    final season = ugcSeason;
    final id = season?.id;
    final mid = owner?.mid;
    if (season != null && id != null && mid != null) {
      return SeasonInfo(
        index: index,
        id: id,
        title: season.title ?? '',
        cover: season.cover ?? '',
        mid: mid,
        uname: owner?.name ?? '',
      );
    }

    return null;
  }

  VideoDetailData({
    this.bvid,
    this.aid,
    this.videos,
    this.copyright,
    this.pic,
    this.title,
    this.pubdate,
    this.ctime,
    this.desc,
    this.descV2,
    this.duration,
    this.rights,
    this.owner,
    this.stat,
    this.argueInfo,
    this.cid,
    this.dimension,
    this.seasonId,
    this.isUpowerExclusive,
    this.pages,
    this.ugcSeason,
    this.staff,
    this.redirectUrl,
  });

  factory VideoDetailData.fromJson(Map<String, dynamic> json) =>
      VideoDetailData(
        bvid: json['bvid'] is String ? json['bvid'] as String : null,
        aid: safeToInt(json['aid']),
        videos: safeToInt(json['videos']),
        copyright: safeToInt(json['copyright']),
        pic: json['pic'] is String ? json['pic'] as String : null,
        title: json['title'] is String ? json['title'] as String : null,
        pubdate: safeToInt(json['pubdate']),
        ctime: safeToInt(json['ctime']),
        desc: json['desc'] is String ? json['desc'] as String : null,
        descV2: json['desc_v2'] is List
            ? (json['desc_v2'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(DescV2.fromJson)
                  .toList()
            : null,
        duration: safeToInt(json['duration']),
        rights: json['rights'] is Map<String, dynamic>
            ? Rights.fromJson(json['rights'] as Map<String, dynamic>)
            : null,
        owner: json['owner'] is Map<String, dynamic>
            ? Owner.fromJson(json['owner'] as Map<String, dynamic>)
            : null,
        stat: json['stat'] is Map<String, dynamic>
            ? VideoStat.fromJson(json['stat'] as Map<String, dynamic>)
            : null,
        argueInfo: json['argue_info'] is Map<String, dynamic>
            ? ArgueInfo.fromJson(json['argue_info'] as Map<String, dynamic>)
            : null,
        cid: safeToInt(json['cid']),
        dimension: json['dimension'] is Map<String, dynamic>
            ? Dimension.fromJson(json['dimension'] as Map<String, dynamic>)
            : null,
        seasonId: safeToInt(json['season_id']),
        isUpowerExclusive: safeToBool(json['is_upower_exclusive']),
        pages: json['pages'] is List
            ? (json['pages'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(Part.fromJson)
                  .toList()
            : null,
        ugcSeason: json['ugc_season'] is Map<String, dynamic>
            ? UgcSeason.fromJson(json['ugc_season'] as Map<String, dynamic>)
            : null,
        staff: json['staff'] is List
            ? (json['staff'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(Staff.fromJson)
                  .toList()
            : null,
        redirectUrl: nonNullOrEmptyString(
          json['redirect_url'] is String ? json['redirect_url'] as String : null,
        ),
      );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is VideoDetailData) {
      return cid == other.cid;
    }
    return false;
  }

  @override
  int get hashCode => cid.hashCode;
}
