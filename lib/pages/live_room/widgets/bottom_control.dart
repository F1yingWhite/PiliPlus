import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/video/widgets/header_mixin.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/common_btn.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/play_pause_btn.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

const _kBtnHeight = 40.0;

class BottomControl extends StatefulWidget {
  const BottomControl({
    super.key,
    required this.plPlayerController,
    required this.liveRoomCtr,
    required this.onRefresh,
    this.subTitleStyle = const TextStyle(fontSize: 12),
    this.titleStyle = const TextStyle(fontSize: 14),
  });

  final PlPlayerController plPlayerController;
  final LiveRoomController liveRoomCtr;
  final VoidCallback onRefresh;

  final TextStyle subTitleStyle;
  final TextStyle titleStyle;

  @override
  State<BottomControl> createState() => _BottomControlState();
}

class _BottomControlState extends State<BottomControl> with HeaderMixin {
  late final LiveRoomController liveRoomCtr = widget.liveRoomCtr;
  @override
  late final PlPlayerController plPlayerController = widget.plPlayerController;
  @override
  ThemeData get theme => ThemeUtils.darkTheme;

  @override
  Widget build(BuildContext context) {
    final isFullScreen = plPlayerController.isFullScreen.value;
    final darkTheme = ThemeUtils.darkTheme;
    final darkColorScheme = darkTheme.colorScheme;
    final menuBgColor =
        darkTheme.popupMenuTheme.color ??
        darkColorScheme.surfaceContainerHigh;
    final menuShape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(Radius.circular(10)),
      side: BorderSide(
        color: darkColorScheme.outlineVariant.withValues(alpha: 0.24),
        width: 0.6,
      ),
    );
    return Padding(
      padding: const .symmetric(horizontal: 14, vertical: 8),
      child: Material(
        type: .transparency,
        child: Row(
          children: [
            PlayOrPauseButton(plPlayerController: plPlayerController),
            ComBtn(
              height: _kBtnHeight,
              tooltip: '刷新',
              icon: const Icon(
                Icons.refresh,
                size: 18,
                color: Colors.white,
              ),
              onTap: widget.onRefresh,
            ),
            const Spacer(),
            ComBtn(
              height: _kBtnHeight,
              tooltip: '屏蔽',
              icon: const Icon(
                size: 18,
                Icons.block,
                color: Colors.white,
              ),
              onTap: () {
                if (kDebugMode || liveRoomCtr.isMainLogin) {
                  Get.toNamed(
                    '/liveDmBlockPage',
                    parameters: {
                      'roomId': liveRoomCtr.roomId.toString(),
                    },
                    arguments: liveRoomCtr,
                  );
                } else {
                  SmartDialog.showToast('账号未登录');
                }
              },
            ),
            const SizedBox(width: 3),
            Obx(
              () {
                final enableShowLiveDanmaku =
                    plPlayerController.enableShowLiveDanmaku.value;
                return ComBtn(
                  height: _kBtnHeight,
                  tooltip: "${enableShowLiveDanmaku ? '关闭' : '开启'}弹幕",
                  icon: enableShowLiveDanmaku
                      ? const Icon(
                          size: 18,
                          CustomIcons.dm_on,
                          color: Colors.white,
                        )
                      : const Icon(
                          size: 18,
                          CustomIcons.dm_off,
                          color: Colors.white,
                        ),
                  onTap: () {
                    final newVal = !enableShowLiveDanmaku;
                    plPlayerController.enableShowLiveDanmaku.value = newVal;
                    if (!plPlayerController.tempPlayerConf) {
                      GStorage.setting.put(
                        SettingBoxKey.enableShowLiveDanmaku,
                        newVal,
                      );
                    }
                  },
                );
              },
            ),
            ComBtn(
              height: _kBtnHeight,
              tooltip: '弹幕设置',
              icon: const Icon(
                size: 18,
                CustomIcons.dm_settings,
                color: Colors.white,
              ),
              onTap: () => showSetDanmaku(isLive: true),
            ),
            Obx(
              () {
                final currentFit = plPlayerController.videoFit.value;
                return PopupMenuButton<VideoFitType>(
                  tooltip: '画面比例',
                  initialValue: currentFit,
                  color: menuBgColor,
                  shape: menuShape,
                  itemBuilder: (context) {
                    return VideoFitType.values
                        .map(
                          (boxFit) {
                            final isSelected = boxFit == currentFit;
                            return PopupMenuItem<VideoFitType>(
                              height: 36,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              value: boxFit,
                              onTap: () =>
                                  plPlayerController.toggleVideoFit(boxFit),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                spacing: 12,
                                children: [
                                  Text(
                                    boxFit.desc,
                                    style: TextStyle(
                                      color: isSelected
                                          ? darkColorScheme.primary
                                          : darkColorScheme.onSurface,
                                      fontSize: 13,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : null,
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(
                                      Icons.check,
                                      size: 16,
                                      color: darkColorScheme.primary,
                                    ),
                                ],
                              ),
                            );
                          },
                        )
                        .toList();
                  },
                  child: SizedBox(
                    height: _kBtnHeight,
                    child: Center(
                      widthFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          currentFit.desc,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            Obx(
              () {
                final quality = liveRoomCtr.currentQn.value;
                if (quality == null) {
                  return const SizedBox.shrink();
                }
                return PopupMenuButton<LiveQuality>(
                  tooltip: '画质',
                  padding: .zero,
                  initialValue: quality,
                  onSelected: liveRoomCtr.changeQn,
                  color: menuBgColor,
                  shape: menuShape,
                  itemBuilder: (context) {
                    return liveRoomCtr.acceptQnList
                        .map(
                          (e) {
                            final isSelected = e == quality;
                            return PopupMenuItem<LiveQuality>(
                              height: 36,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              value: e,
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                spacing: 12,
                                children: [
                                  Text(
                                    e.desc,
                                    style: TextStyle(
                                      color: isSelected
                                          ? darkColorScheme.primary
                                          : darkColorScheme.onSurface,
                                      fontSize: 13,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : null,
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(
                                      Icons.check,
                                      size: 16,
                                      color: darkColorScheme.primary,
                                    ),
                                ],
                              ),
                            );
                          },
                        )
                        .toList();
                  },
                  child: SizedBox(
                    height: _kBtnHeight,
                    child: Center(
                      widthFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          quality.desc,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            if (!plPlayerController.isDesktopPip)
              ComBtn(
                height: _kBtnHeight,
                tooltip: isFullScreen ? '退出全屏' : '全屏',
                icon: isFullScreen
                    ? const Icon(
                        Icons.fullscreen_exit,
                        size: 24,
                        color: Colors.white,
                      )
                    : const Icon(
                        Icons.fullscreen,
                        size: 24,
                        color: Colors.white,
                      ),
                onTap: () =>
                    plPlayerController.triggerFullScreen(status: !isFullScreen),
                onSecondaryTap: () => plPlayerController.triggerFullScreen(
                  status: !isFullScreen,
                  inAppFullScreen: true,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
