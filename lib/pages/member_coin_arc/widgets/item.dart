import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models/common/stat_type.dart';
import 'package:PiliPlus/models_new/member/coin_like_arc/item.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class MemberCoinLikeItem extends StatefulWidget {
  final CoinLikeArcItem item;

  const MemberCoinLikeItem({
    super.key,
    required this.item,
  });

  @override
  State<MemberCoinLikeItem> createState() => _MemberCoinLikeItemState();
}

class _MemberCoinLikeItemState extends State<MemberCoinLikeItem> {
  bool _isOpening = false;

  Future<void> _onTap() async {
    final item = widget.item;
    if (item.isPgc == true) {
      if (item.uri?.isNotEmpty == true) {
        PageUtils.viewPgcFromUri(item.uri!);
      }
      return;
    }

    final aid = int.tryParse(item.param ?? '');
    if (aid == null || _isOpening) return;
    _isOpening = true;
    try {
      final res = await SearchHttp.ab2cWithDimension(aid: item.param);
      if (!mounted) return;
      final cid = res?.cid;
      if (cid != null) {
        PageUtils.toVideoPage(
          aid: aid,
          cid: cid,
          cover: item.cover,
          title: item.title,
          dimension: res!.dimension,
        );
      }
    } finally {
      _isOpening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    void onLongPress() => imageSaveDialog(
      title: item.title,
      cover: item.cover,
      aid: item.param,
    );
    return Card(
      child: InkWell(
        onTap: _onTap,
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        borderRadius: const .all(.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AspectRatio(
                  aspectRatio: Style.aspectRatio,
                  child: NetworkImgLayer.adaptive(
                    src: item.cover,
                    borderRadius: const .vertical(top: .circular(12)),
                  ),
                ),
                if (item.isCooperation == true)
                  const PBadge(
                    text: '合作',
                    top: 6,
                    right: 6,
                  )
                else if (item.isSteins == true)
                  const PBadge(
                    text: '互动',
                    top: 6,
                    right: 6,
                  ),
                if (item.duration != null && item.duration! > 0)
                  PBadge(
                    bottom: 6,
                    right: 6,
                    type: PBadgeType.gray,
                    text: DurationUtils.formatDuration(item.duration),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(5, 6, 0, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${item.title ?? ''}\n',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StatWidget(
                                type: StatType.play,
                                value: item.play,
                              ),
                              const SizedBox(width: 8),
                              StatWidget(
                                type: StatType.danmaku,
                                value: item.danmaku,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        DateFormatUtils.dateFormat(
                          item.ctime,
                          short: VideoCardV.shortFormat,
                          long: VideoCardV.longFormat,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
