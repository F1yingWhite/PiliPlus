import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliPlus/models_new/history/history.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:material_ui/material_ui.dart'
    show ColorScheme, Widget, Positioned;

class HistoryItemModel with MultiSelectData {
  String? title;
  String? cover;
  List<String>? covers;
  String? uri;
  late History history;
  int? videos;
  String? authorName;
  int? authorMid;
  int? viewAt;
  int? progress;
  String? badge;
  String? showTitle;
  int? duration;
  bool get hasDuration => duration != null && duration != 0;
  int? isFav;
  int? kid;
  String? tagName;
  int? liveStatus;

  Widget? get label => isFav == 1
      ? const PBadge(
          text: '已收藏',
          top: 6.0,
          right: 6.0,
          type: .gray,
        )
      : badge?.isNotEmpty == true
      ? PBadge(
          text: badge,
          top: 6.0,
          right: 6.0,
          type: history.business == 'live' && liveStatus != 1
              ? .gray
              : .primary,
        )
      : null;

  Iterable<Widget> progressIndicator(ColorScheme colorScheme) sync* {
    yield PBadge(
      text: progress == -1
          ? '已看完'
          : '${DurationUtils.formatDuration(progress)}/${DurationUtils.formatDuration(duration)}',
      right: 6.0,
      bottom: 8.0,
      type: .gray,
    );
    if (progress != null &&
        progress != 0 &&
        (progress == -1 || (duration != null && duration! > 0))) {
      yield Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: VideoProgressIndicator(
          color: colorScheme.primary,
          backgroundColor: colorScheme.secondaryContainer,
          progress: progress == -1
              ? 1.0
              : (progress! / duration!).clamp(0.0, 1.0),
        ),
      );
    }
  }

  /// The history API uses seconds as the progress unit
  /// while the player expects milliseconds.
  ///
  /// The history API uses `-1` to indicate that the video has been fully watched.
  /// When reopened, playback should start from the beginning to avoid resuming from
  /// the last playback position associated with the video streaming account.
  late bool _isProgressStale = false;
  int? get playbackProgress {
    if (_isProgressStale) return null;
    _isProgressStale = true;
    final progress = this.progress;
    if (progress == null) return null;
    return progress == -1 ? 0 : progress * Duration.millisecondsPerSecond;
  }

  HistoryItemModel({
    this.title,
    this.cover,
    this.covers,
    this.uri,
    required this.history,
    this.videos,
    this.authorName,
    this.authorMid,
    this.viewAt,
    this.progress,
    this.badge,
    this.showTitle,
    this.duration,
    this.isFav,
    this.kid,
    this.tagName,
    this.liveStatus,
  });

  factory HistoryItemModel.fromJson(Map<String, dynamic> json) =>
      HistoryItemModel(
        title: json['title'] is String ? json['title'] as String : null,
        cover: json['cover'] is String ? json['cover'] as String : null,
        covers: json['covers'] is List
            ? (json['covers'] as List).fromCast<String>()
            : null,
        uri: json['uri'] is String ? json['uri'] as String : null,
        history: json['history'] is Map<String, dynamic>
            ? History.fromJson(json['history'] as Map<String, dynamic>)
            : History(),
        videos: safeToInt(json['videos']),
        authorName: json['author_name'] is String
            ? json['author_name'] as String
            : null,
        authorMid: safeToInt(json['author_mid']),
        viewAt: safeToInt(json['view_at']),
        progress: safeToInt(json['progress']),
        badge: json['badge'] is String ? json['badge'] as String : null,
        showTitle: json['show_title'] is String
            ? json['show_title'] as String
            : null,
        duration: safeToInt(json['duration']),
        isFav: safeToInt(json['is_fav']),
        kid: safeToInt(json['kid']),
        tagName: json['tag_name'] is String ? json['tag_name'] as String : null,
        liveStatus: safeToInt(json['live_status']),
      );
}
