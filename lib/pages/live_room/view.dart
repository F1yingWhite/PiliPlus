import 'dart:async' show StreamSubscription;
import 'dart:io' show Platform;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/extra_hittest_stack.dart';
import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/modal_bottom_sheet_layout.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show tabBarScrollPhysics;
import 'package:PiliPlus/common/widgets/simple_colored_box.dart';
import 'package:PiliPlus/models/common/live/live_contribution_rank_type.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/live/live_superchat/item.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/fans_medal/controller.dart';
import 'package:PiliPlus/pages/fans_medal/medal_setting_mixin.dart';
import 'package:PiliPlus/pages/live_emote/controller.dart';
import 'package:PiliPlus/pages/live_room/contribution_rank/controller.dart';
import 'package:PiliPlus/pages/live_room/contribution_rank/view.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/live_room/medal/medal_mixin.dart';
import 'package:PiliPlus/pages/live_room/superchat/superchat_card.dart';
import 'package:PiliPlus/pages/live_room/superchat/superchat_panel.dart';
import 'package:PiliPlus/pages/live_room/widgets/bottom_control.dart';
import 'package:PiliPlus/pages/live_room/widgets/chat_panel.dart';
import 'package:PiliPlus/pages/live_room/widgets/header_control.dart';
import 'package:PiliPlus/pages/live_room/widgets/like_button.dart';
import 'package:PiliPlus/pages/live_room/widgets/live_player_layout.dart';
import 'package:PiliPlus/pages/live_room/widgets/live_room_layout.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart';
import 'package:PiliPlus/services/service_locator.dart'
    show notifyVideoDetailDispose;
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/colors.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/mobile_observer.dart';
import 'package:PiliPlus/utils/ohos/pip_helper.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piliplus_share/resize_image/image.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';

const baseWhite = Color(0xFFEEEEEE);

const SystemUiOverlayStyle _kLiveOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  statusBarBrightness: Brightness.dark,
  statusBarIconBrightness: Brightness.light,
  systemNavigationBarIconBrightness: Brightness.light,
  systemStatusBarContrastEnforced: false,
  systemNavigationBarContrastEnforced: false,
);

class LiveRoomPage extends StatefulWidget {
  const LiveRoomPage({super.key});

  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

class _LiveRoomPageState extends State<LiveRoomPage>
    with
        WidgetsBindingObserver,
        RouteAware,
        RouteAwareMixin,
        MedalSettingMixin,
        LiveMedalMixin,
        SingleTickerProviderStateMixin {
  late final fullScreenSCWidth = Pref.fullScreenSCWidth;
  PlayOwner get _playOwner => (tag: heroTag, type: null);
  final String heroTag = Utils.generateRandomString(6);
  @override
  late final LiveRoomController liveController;
  late final PlPlayerController plPlayerController;
  bool get isFullScreen => plPlayerController.isFullScreen.value;
  @override
  ThemeData get pageTheme => ThemeUtils.darkTheme;
  @override
  final colorScheme = ThemeUtils.darkTheme.colorScheme;
  @override
  FansMedalController get medalController => liveController.medalController;

  AnimationController? _toolbarAnimCtr;
  AnimationController get toolbarAnimCtr =>
      _toolbarAnimCtr ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 180),
      );

  late bool isPortrait;
  late EdgeInsets padding;
  double? _brightness;
  StreamSubscription<bool>? _fsSub;
  bool _lastPipMode = false;

  bool get _isPipMode =>
      (Platform.isAndroid && AndroidHelper.isPipMode) ||
      (PlatformUtils.isOhos && OhosPipHelper.isActive) ||
      plPlayerController.isDesktopPip;

  @override
  void initState() {
    super.initState();
    addObserverMobile(this);
    liveController = Get.put(LiveRoomController(heroTag), tag: heroTag);
    plPlayerController = liveController.plPlayerController
      ..visible = true
      ..addStatusLister(playerListener);
    _lastPipMode = _isPipMode;
    if (liveController.enableFSSC) {
      _fsSub = plPlayerController.isFullScreen.listen((fs) {
        if (!fs && !plPlayerController.isDesktopPip) {
          liveController.fsSC.value = null;
        }
      });
    }
    _setPlayCallBack();
    if (plPlayerController.removeSafeArea) {
      hideSystemBar();
    }
    if (Platform.isAndroid) {
      PiliAndroidHelper.pipModeNotifier.addListener(_onAndroidPipModeChanged);
    }
  }

  void _onAndroidPipModeChanged() {
    if (!mounted) return;
    final isPipMode = _isPipMode;
    _lastPipMode = isPipMode;
    setState(() {});
    if (!PiliAndroidHelper.pipModeNotifier.value) {
      plPlayerController.flushPendingOrientationResetAfterPip();
    }
  }

  void _setPlayCallBack() {
    PlPlayerController.setPlayCallBack(
      plPlayerController.play,
      playOwner: _playOwner,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (plPlayerController.removeSafeArea) {
      padding = .zero;
    } else {
      padding = MediaQuery.viewPaddingOf(context);
    }
    isPortrait = GlobalData().horizontalScreen
        ? MediaQuery.isPortraitOf(context)
        : true;
  }

  void _onPushPopupRoute() {
    liveController.isPlaying = plPlayerController.playerStatus.isPlaying;
  }

  void _onPopPopupRoute() {
    if (!mounted) return;
    if (PlPlayerController.playOwner != _playOwner) {
      _onPopNext();
    }
  }

  @override
  void didPopNext() {
    addObserverMobile(this);
    plPlayerController.visible = true;
    if (mounted &&
        (PlatformUtils.isOhos ||
            (Platform.isAndroid &&
                (!plPlayerController.setSystemBrightness ||
                    plPlayerController.usedAppBrightnessFallback)))) {
      if (_brightness != null) {
        plPlayerController.brightness.value = _brightness!;
        if (_brightness != -1.0) {
          ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(
            _brightness!,
          );
        } else {
          plPlayerController.usedAppBrightnessFallback = false;
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      } else {
        plPlayerController.usedAppBrightnessFallback = false;
        ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
      }
    }
    _onPopNext();
    super.didPopNext();
  }

  Future<void> _onPopNext() async {
    if (!plPlayerController.isLive) {
      plPlayerController.isLive = true;
      liveController.isLoaded.refresh();
    }
    plPlayerController.danmakuController = liveController.danmakuController;
    _setPlayCallBack();
    liveController.startService(startDM: false);
    if (plPlayerController.playerStatus.isPlaying &&
        plPlayerController.cid == null) {
      liveController
        ..danmakuController?.resume()
        ..startLiveMsgStream();
    } else {
      final shouldPlay = liveController.isPlaying ?? false;
      if (shouldPlay) {
        liveController
          ..danmakuController?.resume()
          ..startLiveMsgStream();
      }
      await liveController.playerInit(autoplay: shouldPlay);
    }
    if (!mounted) return;
    plPlayerController.addStatusLister(playerListener);
    if (Platform.isAndroid &&
        plPlayerController.isAutoEnterPip &&
        plPlayerController.playerStatus.isPlaying) {
      plPlayerController.enterPip(autoEnter: true);
    }
  }

  @override
  void didPushNext() {
    removeObserverMobile(this);
    if (Platform.isAndroid && plPlayerController.isAutoEnterPip) {
      PiliAndroidHelper.disableAutoEnterPip();
    }
    _brightness = plPlayerController.brightness.value;
    if (PlatformUtils.isOhos ||
        (Platform.isAndroid &&
            (!plPlayerController.setSystemBrightness ||
                plPlayerController.brightness.value >= 0 ||
                plPlayerController.usedAppBrightnessFallback))) {
      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
    }
    plPlayerController.exitFullScreenForRoutePush();
    plPlayerController
      ..visible = false
      ..removeStatusLister(playerListener);
    liveController
      ..danmakuController?.clear()
      ..stopService(stopTrace: false)
      ..isPlaying = plPlayerController.playerStatus.isPlaying;
    super.didPushNext();
  }

  void playerListener(PlayerStatus status) {
    if (status.isPlaying) {
      liveController
        ..danmakuController?.resume()
        ..startService();
    } else {
      liveController
        ..danmakuController?.pause()
        ..stopService();
    }
  }

  @override
  void dispose() {
    _fsSub?.cancel();
    _fsSub = null;
    removeObserverMobile(this);
    if (Platform.isAndroid) {
      PiliAndroidHelper.pipModeNotifier.removeListener(
        _onAndroidPipModeChanged,
      );
    }
    notifyVideoDetailDispose(heroTag);
    final shouldResetBrightness =
        PlatformUtils.isOhos ||
        (Platform.isAndroid &&
            (!plPlayerController.setSystemBrightness ||
                plPlayerController.brightness.value >= 0 ||
                plPlayerController.usedAppBrightnessFallback));
    if (PlPlayerController.playOwner == _playOwner) {
      PlPlayerController.setPlayCallBack(null);
    }
    plPlayerController
      ..removeStatusLister(playerListener)
      ..dispose();
    if (shouldResetBrightness && PlPlayerController.instance == null) {
      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
    }
    Get.delete<LiveEmotePanelController>(tag: liveController.roomId.toString());
    for (final e in LiveContributionRankType.values) {
      Get.delete<ContributionRankController>(
        tag: '${liveController.roomId}${e.name}',
      );
    }
    _toolbarAnimCtr?.dispose();
    _toolbarAnimCtr = null;
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    final isPipMode = _isPipMode;
    if (!isPipMode) {
      plPlayerController.flushPendingOrientationResetAfterPip();
    }
    if (isPipMode != _lastPipMode) {
      _lastPipMode = isPipMode;
      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (PlatformUtils.isOhos && OhosPipHelper.isActive) {
      return;
    }
    if (Platform.isAndroid && AndroidHelper.isPipMode && state == .inactive) {
      return;
    }
    if (plPlayerController.visible = state == .resumed) {
      if (!_isPipMode) {
        plPlayerController.flushPendingOrientationResetAfterPip();
      }
      if (!plPlayerController.showDanmaku) {
        liveController
          ..refreshMsgIfNeeded()
          ..startService(
            startTrace: false,
            startDM: plPlayerController.playerStatus.isPlaying,
          );
        plPlayerController.showDanmaku = true;
      }
    } else if (state == .paused) {
      liveController.stopService(
        stopTrace: false,
        stopDM: !plPlayerController.isDesktopPip,
      );
      plPlayerController
        ..showDanmaku = false
        ..danmakuController?.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget child = Obx(_onBuild);
    if (plPlayerController.keyboardControl) {
      child = PlayerFocus(
        plPlayerController: plPlayerController,
        onSendDanmaku: liveController.onSendDanmaku,
        onRefresh: liveController.queryLiveUrl,
        child: child,
      );
    }
    child = Theme(data: pageTheme, child: child);
    if (PlatformUtils.isMobile) {
      child = AnnotatedRegion<SystemUiOverlayStyle>(
        value: _kLiveOverlayStyle,
        child: child,
      );
    }
    return child;
  }

  Widget _playerBuilder(Alignment alignment, bool needDm, bool isPipMode) {
    if (liveController.isLoaded.value && plPlayerController.isLive) {
      final roomInfoH5 = liveController.roomInfoH5.value;
      return PLVideoPlayer(
        alignment: alignment,
        plPlayerController: plPlayerController,
        toolbarAnimCtr: toolbarAnimCtr,
        headerControl: LiveHeaderControl(
          toolbarAnimCtr: toolbarAnimCtr,
          title: roomInfoH5?.roomInfo?.title,
          upName: roomInfoH5?.anchorInfo?.baseInfo?.uname,
          plPlayerController: plPlayerController,
          onSendDanmaku: liveController.onSendDanmaku,
          onPlayAudio: liveController.queryLiveUrl,
          isPortrait: isPortrait,
          liveController: liveController,
          onlineWidget: onlineWidget,
        ),
        bottomControl: BottomControl(
          plPlayerController: plPlayerController,
          liveRoomCtr: liveController,
          onRefresh: liveController.queryLiveUrl,
        ),
        danmuWidget: !needDm
            ? null
            : RepaintBoundary(
                child: Builder(
                  builder: (_) {
                    final liveDanmaku = LiveDanmaku(
                      liveRoomController: liveController,
                      plPlayerController: plPlayerController,
                      isFullScreen: isFullScreen,
                      isPipMode: isPipMode,
                    );
                    return Obx(() {
                      final enableShow =
                          plPlayerController.enableShowLiveDanmaku.value;
                      final rawOpacity =
                          plPlayerController.danmakuOpacity.value;
                      return AnimatedOpacity(
                        opacity: enableShow
                            ? (rawOpacity >= 0.999 ? 1.0 : rawOpacity)
                            : 0,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeInOutCubic,
                        child: TickerMode(
                          enabled: enableShow,
                          child: liveDanmaku,
                        ),
                      );
                    });
                  },
                ),
              ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget videoPlayerPanel(
    bool isFullScreen, {
    bool isPipMode = false,
    Alignment alignment = .center,
    bool needDm = true,
  }) {
    Widget player = LivePlayerLayout(
      scWidth: fullScreenSCWidth,
      padding: padding.left,
      player: Obx(() => _playerBuilder(alignment, needDm, isPipMode)),
      sc: liveController.enableFSSC && isFullScreen
          ? RepaintBoundary(child: Obx(_buildFSSC))
          : null,
    );
    if (kDebugMode && liveController.enableFSSC) {
      player = Stack(
        clipBehavior: .none,
        children: [
          Positioned.fill(child: player),
          if (isFullScreen) ...[
            Positioned(
              top: 50,
              right: 0,
              child: TextButton(
                onPressed: () {
                  final item = SuperChatItem.random;
                  liveController
                    ..fsSC.value = item
                    ..addDm(item)
                    ..superChatMsg.insert(0, item);
                },
                child: const Text('add superchat'),
              ),
            ),
            Positioned(
              right: 0,
              top: 90,
              child: TextButton(
                onPressed: () => liveController.fsSC.value = null,
                child: const Text('remove superchat'),
              ),
            ),
          ],
        ],
      );
    }
    return SimpleColoredBox(
      isAntiAlias: false,
      color: !isPortrait || isFullScreen ? Colors.transparent : Colors.black,
      child: popScope(
        canPop: !isFullScreen && !plPlayerController.isDesktopPip,
        onPopInvokedWithResult: plPlayerController.onPopInvokedWithResult,
        child: player,
      ),
    );
  }

  Widget _buildFSSC() {
    final item = liveController.fsSC.value;
    if (item == null) return const SizedBox.shrink();
    final scOpacity = liveController.fsSCOpacity.clamp(0.0, 1.0);

    Widget child = ExtraHitTestStack(
      clipBehavior: .none,
      children: [
        SuperChatCard(
          item: item,
          opacity: scOpacity,
          onRemove: () => liveController.fsSC.value = null,
          onReport: () => liveController.reportSC(item),
        ),
        Positioned(
          right: -14,
          top: -14,
          child: SizedBox.square(
            dimension: 40,
            child: IconButton(
              tooltip: '关闭',
              padding: .zero,
              onPressed: () => liveController.fsSC.value = null,
              icon: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xB8000000).withValues(
                    alpha: (0xB8 / 255.0) * scOpacity,
                  ),
                  shape: .circle,
                ),
                child: SizedBox.square(
                  dimension: 24,
                  child: Icon(
                    Icons.clear,
                    size: 14,
                    color: Colors.white.withValues(alpha: scOpacity),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    if (liveController.fsSCScale != 1.0) {
      child = Transform.scale(
        alignment: .bottomLeft,
        scale: liveController.fsSCScale,
        child: child,
      );
    }
    return child;
  }

  Widget _buildBackground() {
    final appBackground =
        liveController.roomInfoH5.value?.roomInfo?.appBackground;
    final rawDpr = MediaQuery.devicePixelRatioOf(context);
    final capOhosDpr = PlatformUtils.isOhos && rawDpr > 2.25;

    if (appBackground != null && appBackground.isNotEmpty) {
      final width = MediaQuery.sizeOf(context).width;
      final image = CachedNetworkImage(
        fit: .cover,
        width: width,
        gaplessPlayback: true,
        color: const Color.fromRGBO(255, 255, 255, 0.6),
        colorBlendMode: BlendMode.modulate,
        imageUrl: ImageUtils.safeThumbnailUrl(appBackground, quality: 60),
      );
      if (capOhosDpr) {
        return MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2.25),
          child: image,
        );
      }
      return image;
    } else {
      final image = ResizedImage.asset(
        fit: .cover,
        gaplessPlayback: true,
        Assets.livingBackground,
      );
      if (capOhosDpr) {
        return MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2.25),
          child: image,
        );
      }
      return image;
    }
  }

  Widget _onBuild() {
    final isPipMode = _isPipMode;
    _lastPipMode = isPipMode;
    final isFullScreen = this.isFullScreen || isPipMode;

    final background = Obx(_buildBackground);

    final isVertical = liveController.isVertical.value;
    final isPP = isPortrait && isVertical;
    final Alignment alignment;
    final bool needDm;
    if (isPP && !isFullScreen) {
      alignment = .topCenter;
      needDm = false;
    } else {
      alignment = .center;
      needDm = true;
    }

    return LiveRoomLayout(
      padding: padding,
      appBar: _buildAppBar(isFullScreen),
      chat: _buildChatWidget(isPP: isPP),
      player: videoPlayerPanel(
        isFullScreen,
        alignment: alignment,
        needDm: needDm,
        isPipMode: isPipMode,
      ),
      input: _buildInputWidget(),
      background: background,
      isVertical: isVertical,
      isPortrait: isPortrait,
      isFullScreen: isFullScreen,
    );
  }

  Widget _onlineBuilder() {
    if (liveController.onlineCount.value case final onlineCount?) {
      return Text(
        '高能观众($onlineCount)',
        style: const TextStyle(fontSize: 12, color: Colors.white),
      );
    }
    return const SizedBox.shrink();
  }

  Widget get onlineWidget => GestureDetector(
    onTap: _showRank,
    child: Obx(_onlineBuilder),
  );

  void _showRank() {
    if (liveController.ruid case final ruid?) {
      _onPushPopupRoute();
      final darkSheetTheme = ThemeUtils.darkTheme.bottomSheetTheme;
      showModalBottomSheet(
        context: context,
        useSafeArea: true,
        clipBehavior: .hardEdge,
        isScrollControlled: true,
        constraints: const BoxConstraints(),
        backgroundColor:
            darkSheetTheme.backgroundColor ??
            ThemeUtils.darkTheme.colorScheme.surface,
        barrierColor: darkSheetTheme.modalBarrierColor,
        shape: darkSheetTheme.shape,
        builder: (context) => Theme(
          data: ThemeUtils.darkTheme,
          child: ModalBottomSheetLayout.all(
            child: ContributionRankPanel(
              ruid: ruid,
              roomId: liveController.roomId,
            ),
          ),
        ),
      ).whenComplete(_onPopPopupRoute);
    }
  }

  Widget _buildTitle() {
    final roomInfoH5 = liveController.roomInfoH5.value;
    if (roomInfoH5 == null) return const SizedBox.shrink();
    final baseInfo = roomInfoH5.anchorInfo?.baseInfo;
    return GestureDetector(
      behavior: .opaque,
      onTap: () {
        if (roomInfoH5.roomInfo?.uid case final uid?) {
          Get.toNamed('/member?mid=$uid');
        }
      },
      child: Row(
        spacing: 10,
        mainAxisSize: .min,
        children: [
          NetworkImgLayer(
            width: 34,
            height: 34,
            type: .avatar,
            src: baseInfo?.face,
          ),
          Flexible(
            child: Column(
              spacing: 1,
              crossAxisAlignment: .start,
              children: [
                Row(
                  spacing: 10,
                  mainAxisSize: .min,
                  crossAxisAlignment: .end,
                  children: [
                    Flexible(
                      child: Text(
                        baseInfo?.uname ?? '',
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    onlineWidget,
                  ],
                ),
                Row(
                  spacing: 10,
                  mainAxisSize: .min,
                  children: [
                    Flexible(child: liveController.watchedWidget),
                    Flexible(child: liveController.timeWidget),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar(bool isFullScreen) {
    final appBar = AppBar(
      primary: !plPlayerController.removeSafeArea,
      systemOverlayStyle: _kLiveOverlayStyle,
      leading: Center(
        child: iconButton(
          size: kLiveBtnSize,
          iconSize: kLiveBtnIconSize,
          tooltip: '返回',
          onPressed: Get.back,
          icon: const Icon(Icons.arrow_back, color: Colors.white),
        ),
      ),
      leadingWidth: 40,
      toolbarHeight: isFullScreen ? 0 : null,
      backgroundColor: Colors.transparent,
      title: isFullScreen ? null : Obx(_buildTitle),
      actions: [
        SizedBox.square(
          dimension: kLiveBtnSize,
          child: PopupMenuButton(
            padding: .zero,
            iconColor: Colors.white,
            icon: const Icon(Icons.more_vert, size: kLiveBtnIconSize),
            itemBuilder: (context) => _menuItems,
          ),
        ),
      ],
    );
    if (!isPortrait && !isFullScreen) {
      return MediaQuery.removePadding(
        context: context,
        removeLeft: true,
        removeRight: true,
        child: appBar,
      );
    }
    return appBar;
  }

  List<PopupMenuItem> get _menuItems => [
    PopupMenuItem(
      height: 40,
      onTap: () => Utils.copyText(liveController.liveUrl),
      child: const Row(
        spacing: 10,
        mainAxisSize: .min,
        children: [
          Icon(Icons.copy, size: 19),
          Text('复制链接'),
        ],
      ),
    ),
    if (PlatformUtils.isMobile)
      PopupMenuItem(
        height: 40,
        onTap: () => ShareUtils.shareText(liveController.liveUrl),
        child: const Row(
          spacing: 10,
          mainAxisSize: .min,
          children: [
            Icon(Icons.share, size: 19),
            Text('分享直播间'),
          ],
        ),
      )
    else
      PopupMenuItem(
        height: 40,
        onTap: () => PageUtils.launchURL(liveController.liveUrl),
        child: const Row(
          spacing: 10,
          mainAxisSize: .min,
          children: [
            Icon(Icons.open_in_browser, size: 19),
            Text('网页打开'),
          ],
        ),
      ),
    if (liveController.roomInfoH5.value != null)
      PopupMenuItem(
        height: 40,
        onTap: () {
          try {
            RoomInfoH5Data roomInfo = liveController.roomInfoH5.value!;
            PageUtils.pmShare(
              context,
              content: {
                "cover": roomInfo.roomInfo!.cover!,
                "sourceID": liveController.roomId.toString(),
                "title": roomInfo.roomInfo!.title!,
                "url": liveController.liveUrl,
                "authorID": roomInfo.roomInfo!.uid.toString(),
                "source": "直播",
                "desc": roomInfo.roomInfo!.title!,
                "author": roomInfo.anchorInfo!.baseInfo!.uname,
              },
            );
          } catch (e) {
            SmartDialog.showToast(e.toString());
          }
        },
        child: const Row(
          spacing: 10,
          mainAxisSize: .min,
          children: [
            Icon(Icons.forward_to_inbox, size: 19),
            Text('分享至消息'),
          ],
        ),
      ),
  ];

  Widget _buildChatWidget({bool isPP = false}) {
    if (!liveController.showSuperChat) {
      return LiveRoomChatPanel(
        isPP: isPP,
        liveRoomController: liveController,
      );
    }
    return PageView(
      controller: liveController.pageController,
      physics: tabBarScrollPhysics,
      onPageChanged: liveController.pageIndex.call,
      horizontalDragGestureRecognizer:
          CustomHorizontalDragGestureRecognizer.new,
      children: [
        LiveRoomChatPanel(
          isPP: isPP,
          liveRoomController: liveController,
        ),
        SuperChatPanel(controller: liveController),
      ],
    );
  }

  Widget _buildDmBtn() {
    final enableShowLiveDanmaku =
        plPlayerController.enableShowLiveDanmaku.value;
    return SizedBox.square(
      dimension: kLiveBtnSize,
      child: IconButton(
        tooltip: '${enableShowLiveDanmaku ? '关闭' : '开启'}弹幕',
        style: const ButtonStyle(padding: WidgetStatePropertyAll(.zero)),
        onPressed: () {
          feedBackSelection();
          liveController.toggleDanmaku();
        },
        icon: enableShowLiveDanmaku
            ? const Icon(
                size: kLiveBtnIconSize,
                CustomIcons.dm_on,
                color: baseWhite,
              )
            : const Icon(
                size: kLiveBtnIconSize,
                CustomIcons.dm_off,
                color: baseWhite,
              ),
      ),
    );
  }

  Widget _buildInputWidget() {
    final child = DecoratedBox(
      decoration: const BoxDecoration(
        color: Colours.white10,
        borderRadius: .vertical(top: .circular(20)),
        border: Border(top: BorderSide(color: Colours.white10)),
      ),
      child: Padding(
        padding: const .only(top: 5, left: 10, right: 10),
        child: GestureDetector(
          behavior: .opaque,
          onTap: liveController.onSendDanmaku,
          child: Padding(
            padding: const .only(top: 5, bottom: 10),
            child: Align(
              alignment: .topCenter,
              child: Row(
                spacing: 6,
                children: [
                  Obx(_buildDmBtn),
                  ?medalBtn,
                  const Expanded(
                    child: Text('发送弹幕', style: TextStyle(color: baseWhite)),
                  ),
                  RepaintBoundary(
                    child: LiveLikeButton(liveController: liveController),
                  ),
                  SizedBox.square(
                    dimension: kLiveBtnSize,
                    child: IconButton(
                      tooltip: '表情',
                      style: const ButtonStyle(
                        padding: WidgetStatePropertyAll(.zero),
                      ),
                      onPressed: () => liveController.onSendDanmaku(true),
                      icon: const Icon(
                        size: kLiveBtnIconSize,
                        color: kLiveIconColor,
                        Icons.emoji_emotions_outlined,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!liveController.showSuperChat) {
      return child;
    }
    return Stack(
      clipBehavior: .none,
      children: [
        child,
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          child: RepaintBoundary(
            child: Obx(
              () => _BorderIndicator(
                radius: const .circular(20),
                isLeft: liveController.pageIndex.value == 0,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BorderIndicator extends LeafRenderObjectWidget {
  const _BorderIndicator({
    required this.radius,
    required this.isLeft,
  });

  final Radius radius;
  final bool isLeft;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderBorderIndicator(
      radius: radius,
      isLeft: isLeft,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderBorderIndicator renderObject,
  ) {
    renderObject
      ..radius = radius
      ..isLeft = isLeft;
  }
}

class _RenderBorderIndicator extends RenderBox {
  _RenderBorderIndicator({
    required this._radius,
    required this._isLeft,
  });

  Radius _radius;
  Radius get radius => _radius;
  set radius(Radius value) {
    if (_radius == value) return;
    _radius = value;
    markNeedsLayout();
  }

  bool _isLeft;
  bool get isLeft => _isLeft;
  set isLeft(bool value) {
    if (_isLeft == value) return;
    _isLeft = value;
    markNeedsPaint();
  }

  @override
  void performLayout() {
    size = constraints.constrainDimensions(constraints.maxWidth, _radius.x);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final size = this.size;
    final canvas = context.canvas;
    final width = size.width / 2;

    BoxBorder.paintNonUniformBorder(
      canvas,
      Rect.fromLTWH(
        offset.dx + (_isLeft ? 0 : width),
        offset.dy,
        width,
        size.height,
      ),
      borderRadius: .only(
        topLeft: _isLeft ? _radius : .zero,
        topRight: _isLeft ? .zero : _radius,
      ),
      textDirection: null,
      top: const BorderSide(),
      color: Colors.white38,
    );
  }
}

class LiveDanmaku extends StatefulWidget {
  final LiveRoomController liveRoomController;
  final PlPlayerController plPlayerController;
  final bool isPipMode;
  final bool isFullScreen;

  const LiveDanmaku({
    super.key,
    required this.liveRoomController,
    required this.plPlayerController,
    this.isPipMode = false,
    required this.isFullScreen,
  });

  @override
  State<LiveDanmaku> createState() => _LiveDanmakuState();

  bool get notFullscreen => !isFullScreen || isPipMode;
}

class _LiveDanmakuState extends State<LiveDanmaku> {
  PlPlayerController get plPlayerController => widget.plPlayerController;
  DanmakuController<DanmakuExtra>? _controller;

  @override
  void didUpdateWidget(LiveDanmaku oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notFullscreen != widget.notFullscreen &&
        !DanmakuOptions.sameFontScale) {
      plPlayerController.danmakuController?.updateOption(
        DanmakuOptions.get(notFullscreen: widget.notFullscreen),
      );
    }
  }

  @override
  void dispose() {
    if (widget.liveRoomController.danmakuController == _controller) {
      widget.liveRoomController.danmakuController = null;
    }
    if (plPlayerController.danmakuController == _controller) {
      plPlayerController.danmakuController = null;
    }
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final option = DanmakuOptions.get(notFullscreen: widget.notFullscreen);
    final screen = DanmakuScreen<DanmakuExtra>(
      createdController: (e) {
        _controller = e;
        widget.liveRoomController.danmakuController =
            plPlayerController.danmakuController = e;
        if (!plPlayerController.playerStatus.isPlaying) {
          e.pause();
        }
      },
      option: option,
    );
    if (PlatformUtils.isOhos) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      if (dpr > 2.0) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(devicePixelRatio: 2.0),
          child: screen,
        );
      }
    }
    return screen;
  }
}
