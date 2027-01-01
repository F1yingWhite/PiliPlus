import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/feedback.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 垂直布局
class LiveCardVApp extends StatelessWidget {
  final CardLiveItem item;
  final bool showFirstFrame;

  const LiveCardVApp({
    super.key,
    required this.item,
    this.showFirstFrame = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = showFirstFrame && item.systemCover?.isNotEmpty == true
        ? item.systemCover
        : item.cover;
    void onLongPress() => imageSaveDialog(
      title: item.title,
      cover: cover,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Card(
          child: InkWell(
            onTap: () => PageUtils.toLiveRoom(item.roomid),
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            borderRadius: const .all(.circular(12)),
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AspectRatio(
                      aspectRatio: Style.aspectRatio,
                      child: NetworkImgLayer.adaptive(
                        src: cover,
                        borderRadius: const .vertical(top: .circular(12)),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: videoStat(),
                    ),
                  ],
                ),
                liveContent(theme),
              ],
            ),
          ),
        ),
        if (!item.feedback.isNullOrEmpty)
          Positioned(
            right: 0,
            bottom: 0,
            width: 40,
            height: 40,
            child: IconButton(
              tooltip: '更多',
              padding: const EdgeInsets.only(right: 4, bottom: 4),
              alignment: Alignment.bottomRight,
              onPressed: () {
                Widget actionButton(Reason r) => SearchText(
                  text: r.name ?? '',
                  onTap: (_) async {
                    final roomId = item.roomid;
                    final id = r.id;
                    final idType = r.idType;
                    if (roomId == null || id == null || idType == null) return;
                    Get.back();
                    SmartDialog.showLoading(msg: '正在提交');
                    try {
                      final res = await LiveHttp.liveFeedback(
                        roomId,
                        id,
                        idType,
                      );
                      if (res.isSuccess) {
                        SmartDialog.showToast('提交成功');
                      } else {
                        res.toast();
                      }
                    } finally {
                      SmartDialog.dismiss(status: SmartStatus.loading);
                    }
                  },
                );

                final feedback = item.feedback;
                if (feedback == null || feedback.isEmpty) return;
                showDialog(
                  context: context,
                  builder: (context) {
                    return SimpleDialog(
                      contentPadding: const .fromLTRB(24, 16, 24, 19),
                      children: [
                        for (var i in feedback) ...[
                          const SizedBox(height: 5),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: i.title,
                                  style: theme.textTheme.titleMedium,
                                ),
                                TextSpan(
                                  text: '\n${i.subtitle ?? ''}',
                                  style: TextStyle(
                                    color: theme.colorScheme.outline,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 8.0,
                            runSpacing: 8.0,
                            children:
                                i.reasons?.map(actionButton).toList() ??
                                const [],
                          ),
                        ],
                        const Divider(),
                        Center(
                          child: FilledButton.tonal(
                            onPressed: Get.back,
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            child: const Text('取消'),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
              icon: Icon(
                Icons.more_vert_outlined,
                size: 17,
                color: theme.colorScheme.outline,
              ),
            ),
          ),
      ],
    );
  }

  Widget liveContent(ThemeData theme) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 8, 5, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              item.title ?? '',
              textAlign: TextAlign.start,
              style: const TextStyle(letterSpacing: 0.3),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Padding(
              padding: EdgeInsets.only(
                right: item.feedback.isNullOrEmpty ? 0 : 22,
              ),
              child: Text(
                item.uname ?? '',
                textAlign: TextAlign.start,
                style: TextStyle(
                  fontSize: theme.textTheme.labelMedium!.fontSize,
                  color: theme.colorScheme.outline,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget videoStat() {
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.fromLTRB(10, 18, 10, 4),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Colors.transparent, Colors.black54],
          tileMode: TileMode.mirror,
        ),
      ),
      child: Row(
        spacing: 4,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              item.areaName ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.white),
            ),
          ),
          if (item.watchedShow?.textLarge case final textLarge?)
            Text(
              textLarge,
              style: const TextStyle(fontSize: 11, color: Colors.white),
            ),
        ],
      ),
    );
  }
}
