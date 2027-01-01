import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/later/bangumi.dart';
import 'package:PiliPlus/models_new/later/rights.dart';
import 'package:PiliPlus/models_new/later/stat.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/parse_bool.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:material_ui/material_ui.dart'
    show ColorScheme, Widget, Positioned;

class LaterItemModel with MultiSelectData {
  int? aid;
  String? pic;
  String? title;
  String? subtitle;
  int? pubdate;
  int? duration;
  String? redirectUrl;
  Rights? rights;
  Owner? owner;
  Stat? stat;
  Bangumi? bangumi;
  int? cid;
  int? progress;
  String? bvid;
  bool? isPgc;
  String? pgcLabel;
  bool? isPugv;
  bool? isCharging;
  Dimension? dimension;

  Widget? get label => isCharging == true
      ? const PBadge(
          text: '充电专属',
          top: 6.0,
          right: 6.0,
          type: .error,
        )
      : rights?.isCooperation == 1
      ? const PBadge(
          text: '合作',
          top: 6.0,
          right: 6.0,
        )
      : pgcLabel != null
      ? PBadge(
          text: pgcLabel,
          top: 6.0,
          right: 6.0,
        )
      : isPugv == true
      ? const PBadge(
          text: '课堂',
          top: 6.0,
          right: 6.0,
        )
      : null;

  Iterable<Widget> progressIndicator(ColorScheme colorScheme) sync* {
    if (progress != null && progress != 0) {
      yield PBadge(
        text: progress == -1
            ? '已看完'
            : '${DurationUtils.formatDuration(progress)}/${DurationUtils.formatDuration(duration)}',
        right: 6,
        bottom: 8,
        type: .gray,
      );
      if (progress == -1 || (duration != null && duration! > 0)) {
        yield Positioned(
          left: 0,
          bottom: 0,
          right: 0,
          child: VideoProgressIndicator(
            color: colorScheme.primary,
            backgroundColor: colorScheme.secondaryContainer,
            progress: progress == -1
                ? 1.0
                : (progress! / duration!).clamp(0.0, 1.0),
          ),
        );
      }
    } else if (duration != null && duration! > 0) {
      yield PBadge(
        text: DurationUtils.formatDuration(duration),
        right: 6.0,
        bottom: 6.0,
        type: .gray,
      );
    }
  }

  LaterItemModel({
    this.aid,
    this.pic,
    this.title,
    this.subtitle,
    this.pubdate,
    this.duration,
    this.redirectUrl,
    this.rights,
    this.owner,
    this.stat,
    this.bangumi,
    this.cid,
    this.progress,
    this.bvid,
    this.isPgc,
    this.pgcLabel,
    this.isPugv,
    this.isCharging,
    this.dimension,
  });

  factory LaterItemModel.fromJson(Map<String, dynamic> json) {
    final title = safeToString(json['title']);
    final bangumiMap = json['bangumi'] is Map<String, dynamic>
        ? json['bangumi'] as Map<String, dynamic>
        : null;
    final season = bangumiMap?['season'];
    final seasonTitle = season is Map ? safeToString(season['title']) : null;
    final chargingPay = json['charging_pay'];
    return LaterItemModel(
      aid: safeToInt(json['aid']),
      pic: safeToString(json['pic']),
      title: title,
      pubdate: safeToInt(json['pubdate']),
      duration: safeToInt(json['duration']),
      redirectUrl: safeToString(json['redirect_url']),
      rights: json['rights'] is Map<String, dynamic>
          ? Rights.fromJson(json['rights'] as Map<String, dynamic>)
          : null,
      owner: json['owner'] is Map<String, dynamic>
          ? Owner.fromJson(json['owner'] as Map<String, dynamic>)
          : null,
      stat: json['stat'] is Map<String, dynamic>
          ? Stat.fromJson(json['stat'] as Map<String, dynamic>)
          : null,
      bangumi: bangumiMap == null ? null : Bangumi.fromJson(bangumiMap),
      subtitle: bangumiMap == null || title == null
          ? null
          : seasonTitle != null
          ? title.replaceFirst('$seasonTitle ', '')
          : title,
      cid: safeToInt(json['cid']),
      progress: safeToInt(json['progress']),
      bvid: safeToString(json['bvid']),
      isPgc: safeToBool(json['is_pgc']),
      pgcLabel: nonNullOrEmptyString(json['pgc_label']),
      isPugv: safeToBool(json['is_pugv']),
      isCharging: chargingPay is Map && chargingPay['level'] != null,
      dimension: json['dimension'] is Map<String, dynamic>
          ? Dimension.fromJson(json['dimension'] as Map<String, dynamic>)
          : null,
    );
  }
}
