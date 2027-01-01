import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/video_popup_menu.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/common/stat_type.dart';
import 'package:PiliPlus/models/home/rcmd/result.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/dimension_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 垂直布局
class VideoCardV extends StatelessWidget {
  final BaseRcmdVideoItemModel videoItem;
  final VoidCallback? onRemove;
  final double? width;

  const VideoCardV({
    super.key,
    required this.videoItem,
    this.onRemove,
    this.width,
  });

  Future<void> onPushDetail() async {
    switch (videoItem.goto) {
      case 'bangumi':
        if (videoItem.param case final param?) {
          PageUtils.viewPgc(epId: param);
        }
        break;
      case 'av':
        final bvid =
            videoItem.bvid ??
            (videoItem.aid != null ? IdUtils.av2bv(videoItem.aid!) : null);
        if (bvid == null) return;
        var cid = videoItem.cid;
        Dimension? dimension;
        if (videoItem is RcmdVideoItemAppModel) {
          dimension = videoItem.uri?.dimension;
        }
        if (cid == null) {
          if (await SearchHttp.ab2cWithDimension(aid: videoItem.aid, bvid: bvid)
              case final res?) {
            cid = res.cid;
            dimension ??= res.dimension;
          }
        }
        if (cid != null) {
          PageUtils.toVideoPage(
            aid: videoItem.aid,
            bvid: bvid,
            cid: cid,
            cover: videoItem.cover,
            title: videoItem.title,
            dimension: dimension,
          );
        }
        break;
      // 动态
      case 'picture':
        final uri = videoItem.uri;
        if (uri == null || uri.isEmpty) return;
        try {
          PiliScheme.routePushFromUrl(uri);
        } catch (err) {
          SmartDialog.showToast(err.toString());
        }
        break;
      default:
        if (videoItem.uri case final uri? when uri.isNotEmpty) {
          PiliScheme.routePushFromUrl(uri);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    void onLongPress() => imageSaveDialog(
      title: videoItem.title,
      cover: videoItem.cover,
      bvid: videoItem.bvid,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Card(
          child: InkWell(
            onTap: onPushDetail,
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            borderRadius: const .all(.circular(12)),
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (width case final cardWidth? when cardWidth > 0)
                      NetworkImgLayer(
                        src: videoItem.cover,
                        width: cardWidth,
                        height: cardWidth / Style.aspectRatio,
                        borderRadius: const .vertical(top: .circular(12)),
                      )
                    else
                      AspectRatio(
                        aspectRatio: Style.aspectRatio,
                        child: NetworkImgLayer.adaptive(
                          src: videoItem.cover,
                          borderRadius: const .vertical(top: .circular(12)),
                        ),
                      ),
                    if (videoItem.duration > 0)
                      PBadge(
                        bottom: 6,
                        right: 7,
                        size: .small,
                        type: .gray,
                        text: DurationUtils.formatDuration(
                          videoItem.duration,
                        ),
                      ),
                  ],
                ),
                content(context),
              ],
            ),
          ),
        ),
        if (videoItem.goto == 'av')
          Positioned(
            right: 0,
            bottom: 0,
            width: 40,
            height: 40,
            child: VideoPopupMenu(
              iconSize: 16,
              padding: const EdgeInsets.fromLTRB(18, 16, 4, 6),
              videoItem: videoItem,
              onRemove: onRemove,
            ),
          ),
      ],
    );
  }

  Widget content(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Padding(
        padding: const .fromLTRB(6, 5, 6, 5),
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Expanded(
              child: Text(
                videoItem.title,
                maxLines: 2,
                overflow: .ellipsis,
                style: const TextStyle(height: 1.38),
              ),
            ),
            videoStat(theme),
            Row(
              spacing: 2,
              children: [
                if (videoItem.goto == 'bangumi')
                  PBadge(
                    text: videoItem.pgcBadge,
                    isStack: false,
                    size: .small,
                    type: .line_primary,
                    fontSize: 9,
                  ),
                if (videoItem.rcmdReason != null)
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: PBadge(
                        text: videoItem.rcmdReason,
                        isStack: false,
                        size: .small,
                        type: .secondary,
                      ),
                    ),
                  ),
                if (videoItem.goto == 'picture')
                  const PBadge(
                    text: '动态',
                    isStack: false,
                    size: .small,
                    type: .line_primary,
                    fontSize: 9,
                  ),
                if (videoItem.isFollowed)
                  const PBadge(
                    text: '已关注',
                    isStack: false,
                    size: .small,
                    type: .secondary,
                  ),
                Expanded(
                  flex: 1,
                  child: Text(
                    videoItem.owner.name.toString(),
                    maxLines: 1,
                    overflow: .ellipsis,
                    semanticsLabel: 'UP：${videoItem.owner.name}',
                    style: TextStyle(
                      height: 1.5,
                      fontSize: theme.textTheme.labelMedium!.fontSize,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
                if (videoItem.goto == 'av') const SizedBox(width: 14),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static final shortFormat = DateFormat('M-d');
  static final longFormat = DateFormat('yy-M-d');

  Widget videoStat(ThemeData theme) {
    final statColor = theme.colorScheme.outline.withValues(alpha: 0.8);
    final statStyle = TextStyle(fontSize: 12, color: statColor);
    final stats = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          StatType.play.iconData,
          semanticLabel: StatType.play.label,
          size: 13,
          color: statColor,
        ),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            NumUtils.numFormat(videoItem.stat.view),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: statStyle,
          ),
        ),
        if (videoItem.goto != 'picture') ...[
          const SizedBox(width: 4),
          Icon(
            StatType.danmaku.iconData,
            semanticLabel: StatType.danmaku.label,
            size: 13,
            color: statColor,
          ),
          const SizedBox(width: 2),
          Flexible(
            child: Text(
              NumUtils.numFormat(videoItem.stat.danmu),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: statStyle,
            ),
          ),
        ],
      ],
    );
    if (videoItem is! RcmdVideoItemModel) {
      return stats;
    }
    final pubdate = DateFormatUtils.dateFormat(
      videoItem.pubdate,
      short: shortFormat,
      long: longFormat,
    );
    if (pubdate.isEmpty) {
      return stats;
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: stats,
          ),
        ),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Text(
              pubdate,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: theme.textTheme.labelSmall!.fontSize,
                color: statColor,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
