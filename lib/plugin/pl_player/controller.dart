import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:convert' show ascii, utf8;
import 'dart:io' show Platform;
import 'dart:math' show max, min;
import 'dart:ui' as ui;

import 'package:PiliPlus/bili_stream/bili_stream_engine.dart';
import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/main.dart' show ensureMediaKitInitialized;
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/audio_normalization.dart';
import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_shot/data.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/double_tap_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/duration.dart';
import 'package:PiliPlus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliPlus/plugin/pl_player/models/heart_beat_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/screenshot_layout.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/asset_utils.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/box_ext.dart';
import 'package:PiliPlus/utils/extension/native_geometry_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/ios/pip_helper.dart';
import 'package:PiliPlus/utils/max_screen_size.dart';
import 'package:PiliPlus/utils/ohos/pip_helper.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:archive/archive.dart' show getCrc32;
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart'
    show DeviceOrientation, HapticFeedback, KeyDownEvent;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:native_device_orientation/native_device_orientation.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi show Size, Rectangle;
import 'package:path/path.dart' as path;
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';

typedef PlayCallback = Future<void>? Function();
typedef PlayOwner = ({String tag, Type? type});

class PlPlayerController with BlockConfigMixin, AudioNormalizationMixin {
  Player? _videoPlayerController;
  VideoController? _videoController;

  static PlPlayerController? _instance;

  PlayerStatus playerStatus = .paused;
  final Rx<PlayerStatus> playerStatusRx = Rx(.paused);

  final Rx<DataStatus> dataStatus = Rx(.none);

  Duration? seekToPos;
  bool hasToasted = false;
  final RxBool isSeeking = false.obs;

  final RxInt position = RxInt(0);
  final RxInt seekPosition = RxInt(0);
  int get progress =>
      isSeeking.value && hoverDx == null ? seekPosition.value : position.value;

  int get positionInMilliseconds =>
      videoPlayerController?.state.position.inMilliseconds ?? 0;

  final RxInt buffered = RxInt(0);

  final RxInt duration = RxInt(0);

  int durationInMilliseconds = 0;

  void updateDuration(Duration value) {
    duration.value = value.inSeconds;
    durationInMilliseconds = value.inMilliseconds;
  }

  int _playerCount = 0;

  late double lastPlaybackSpeed = 1.0;
  final RxDouble _playbackSpeed = Pref.playSpeedDefault.obs;
  late final RxDouble _longPressSpeed = Pref.longPressSpeedDefault.obs;

  final RxDouble volume = RxDouble(
    PlatformUtils.isDesktop ? Pref.desktopVolume : 1.0,
  );
  final setSystemBrightness = Pref.setSystemBrightness;
  bool usedAppBrightnessFallback = false;

  final RxDouble brightness = (-1.0).obs;

  final RxBool showControls = false.obs;

  final RxBool showBrightnessStatus = false.obs;

  final RxBool longPressStatus = false.obs;

  final RxBool controlsLock = false.obs;

  final RxBool isFullScreen = false.obs;
  bool isLive = false;

  bool _isVertical = false;

  final Rx<VideoFitType> videoFit = Rx(.contain);

  late final RxBool continuePlayInBackground =
      Pref.continuePlayInBackground.obs;

  bool _autoPlay = false;

  // 记录历史记录
  int? _aid;
  String? _bvid;
  int? cid;
  int? _epid;
  int? _seasonId;
  int? _pgcType;
  VideoType _videoType = VideoType.ugc;
  int _heartDuration = 0;
  bool _heartSeekDirty = false;
  int? width;
  int? height;

  late final tryLook = !Accounts.get(AccountType.video).isLogin && Pref.p1080;

  bool _hasDataSource = false;
  late DataSource dataSource;

  Timer? _timer;

  Box setting = GStorage.setting;

  // final Durations durations;

  String get bvid => _bvid!;

  /// 视频播放速度
  double get playbackSpeed => _playbackSpeed.value;

  // 长按倍速
  double get longPressSpeed => _longPressSpeed.value;

  /// [videoPlayerController] instance of Player
  Player? get videoPlayerController => _videoPlayerController;

  /// [videoController] instance of Player
  VideoController? get videoController => _videoController;

  bool isMuted = false;

  /// 听视频
  late final RxBool onlyPlayAudio = false.obs;

  /// 后台纯音频模式（跨选集自动连播持久化）
  bool isBackgroundAudioOnly = false;
  StreamSubscription<bool>? _onlyPlayAudioSub;

  /// 镜像
  late final RxBool flipX = false.obs;

  late final RxBool flipY = false.obs;

  final RxBool isBuffering = true.obs;

  /// 全屏方向
  // ignore: unnecessary_getters_setters
  bool get isVertical => _isVertical;

  set isVertical(bool value) {
    _isVertical = value;
  }

  /// 弹幕开关
  late final RxBool enableShowDanmaku = Pref.enableShowDanmaku.obs;
  late final RxBool enableShowLiveDanmaku = Pref.enableShowLiveDanmaku.obs;
  RxBool get enableShowDanmakuAdaptive =>
      isLive ? enableShowLiveDanmaku : enableShowDanmaku;

  late final bool autoPiP = Pref.autoPiP;
  bool get isPipMode =>
      (Platform.isAndroid && AndroidHelper.isPipMode) ||
      (PlatformUtils.isOhos && OhosPipHelper.isActive) ||
      (PlatformUtils.isDesktop && isDesktopPip);
  late bool isDesktopPip = false;
  late nativeapi.Rectangle _lastWindowBounds;
  static nativeapi.Rectangle? _lastPipBounds;

  nativeapi.Rectangle _adjustPipBounds(
    nativeapi.Rectangle lastRect,
    nativeapi.Size size,
    double aspectRatio,
  ) {
    final lastSize = lastRect.size;
    final lastOrientation = lastSize.orientation;
    final orientation = size.orientation;

    if (lastOrientation != orientation) {
      final double width, height;
      switch (orientation) {
        case .portrait:
          if (lastSize.width > size.height) {
            height = min(lastSize.width, _lastWindowBounds.size.height);
            width = height * aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
        case .landscape:
          if (lastSize.height > size.width) {
            width = lastSize.height;
            height = width / aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
      }

      return _lastPipBounds = nativeapi.Rectangle(
        x: lastRect.x,
        y: lastRect.y,
        width: width,
        height: height,
      );
    }
    return _lastPipBounds = nativeapi.Rectangle(
      x: lastRect.x,
      y: lastRect.y,
      width: lastSize.width,
      height: lastSize.width / aspectRatio,
    );
  }

  bool updatePipBounds(Window window) {
    if (isDesktopPip) {
      _lastPipBounds = window.bounds;
      return true;
    }
    return false;
  }

  late final showWindowTitleBar = Pref.showWindowTitleBar;
  late final RxBool isAlwaysOnTop = false.obs;
  void setAlwaysOnTop(bool value, {Window? window}) {
    window ??= WindowController.instance.window;
    if (window == null) return;

    isAlwaysOnTop.value = value;
    window.isAlwaysOnTop = value;
  }

  void exitDesktopPip() {
    if (!isDesktopPip) return;
    final window = WindowController.instance.window;
    if (window == null) return;

    isDesktopPip = false;
    isFullScreen.value = false;
    if (showWindowTitleBar) window.titleBarStyle = .normal;
    window
      ..aspectRatio = 0
      ..minimumSize = DeviceUtils.desktopMinSize
      ..bounds = _lastWindowBounds;
    setAlwaysOnTop(false, window: window);
  }

  void enterDesktopPip() {
    final window = WindowController.instance.window;
    if (window == null) return;

    if (isFullScreen.value) return;

    isDesktopPip = true;
    isFullScreen.value = true;

    _lastWindowBounds = window.bounds;

    if (showWindowTitleBar) window.titleBarStyle = .hidden;

    const shortSide = 280.0;
    const minShortSide = 160.0;
    final nativeapi.Size size;
    final nativeapi.Size minimumSize;
    final player = videoPlayerController;
    final state = (player != null && !player.disposed) ? player.state : null;
    int width = state?.width ?? 0;
    int height = state?.height ?? 0;
    if (width <= 0) width = (this.width ?? 0) > 0 ? this.width! : 16;
    if (height <= 0) height = (this.height ?? 0) > 0 ? this.height! : 9;
    final aspectRatio = width / height;
    if (height > width) {
      size = nativeapi.Size(width: shortSide, height: shortSide / aspectRatio);
      minimumSize = nativeapi.Size(
        width: minShortSide,
        height: minShortSide / aspectRatio,
      );
    } else {
      size = nativeapi.Size(width: shortSide * aspectRatio, height: shortSide);
      minimumSize = nativeapi.Size(
        width: minShortSide * aspectRatio,
        height: minShortSide,
      );
    }

    window.minimumSize = minimumSize;
    setAlwaysOnTop(true, window: window);
    if (_lastPipBounds != null) {
      window.bounds = _adjustPipBounds(_lastPipBounds!, size, aspectRatio);
    } else {
      window.contentSize = size;
    }
    window.aspectRatio = aspectRatio;
  }

  void toggleDesktopPip() {
    if (isDesktopPip) {
      exitDesktopPip();
    } else {
      enterDesktopPip();
    }
  }

  late bool _isAutoEnterPip = false;
  bool get isAutoEnterPip => _isAutoEnterPip;

  static bool get _isCurrVideoPage {
    final routing = Get.routing;
    if (routing.route is! GetPageRoute) {
      return false;
    }
    return _isVideoPage(routing.current);
  }

  static bool _isVideoPage(String routeName) {
    return routeName == '/videoV' || routeName == '/liveRoom';
  }

  void enterPip({bool autoEnter = false}) {
    if (videoPlayerController case NativePlayer(:final state)) {
      if (Platform.isIOS) {
        if (videoController?.id.value case final textureId?) {
          IOSPipHelper.enter(
            textureId,
            width: state.width == 0 ? width : state.width,
            height: state.height == 0 ? height : state.height,
            autoEnter: autoEnter,
            state: _iosPipState(state),
          );
        }
        return;
      }
      if (PlatformUtils.isOhos) {
        OhosPipHelper.enter(
          width: state.width == 0 ? width : state.width,
          height: state.height == 0 ? height : state.height,
          autoEnter: autoEnter,
          isLive: isLive,
          isPlaying: playerStatus.isPlaying,
        );
        return;
      }
      if (Platform.isAndroid) {
        final w = state.width == 0 ? width : state.width;
        final h = state.height == 0 ? height : state.height;
        _lastPipAspectRatio = (w != null && h != null && w > 0 && h > 0)
            ? (w, h)
            : null;
        PageUtils.enterPip(
          autoEnter: autoEnter,
          width: w,
          height: h,
          isLive: isLive,
          isPlaying: playerStatus.isPlaying,
        );
      }
    }
  }

  void _disableAutoEnterPip() {
    if (_isAutoEnterPip) {
      if (Platform.isIOS) {
        IOSPipHelper.disableAutoEnter();
      } else if (PlatformUtils.isOhos) {
        OhosPipHelper.stop();
      } else if (Platform.isAndroid) {
        PiliAndroidHelper.disableAutoEnterPip();
      }
    }
  }

  Map<String, Object> _iosPipState(PlayerState state, [Duration? position]) {
    return {
      'isPlaying': playerStatus.isPlaying,
      'isBuffering': isBuffering.value,
      'isLive': isLive,
      'position': (position ?? state.position).inMilliseconds,
      'duration': durationInMilliseconds,
      'speed': state.rate,
    };
  }

  void _updateIOSPip([Duration? position]) {
    if (Platform.isIOS && IOSPipHelper.needsUpdate) {
      if (_videoPlayerController case final player?) {
        IOSPipHelper.update(_iosPipState(player.state, position));
      }
    }
  }

  // 弹幕相关配置
  late final enableTapDm = PlatformUtils.isMobile && Pref.enableTapDm;
  late final enableTwoFingerDoubleTapDm =
      PlatformUtils.isMobile && Pref.enableTwoFingerDoubleTapDm;
  late RuleFilter filters = Pref.danmakuFilterRule;
  // 关联弹幕控制器
  DanmakuController<DanmakuExtra>? danmakuController;
  bool showDanmaku = true;
  static const int _maxDmStateEntries = 64;
  Set<int> dmState = <int>{};
  late final mergeDanmaku = Pref.mergeDanmaku;
  late final String midHash = getCrc32(
    ascii.encode(Accounts.main.mid.toString()),
    0,
  ).toRadixString(16);
  late final RxDouble danmakuOpacity = Pref.danmakuOpacity.obs;

  late List<double> speedList = Pref.speedList;
  late bool enableAutoLongPressSpeed = Pref.enableAutoLongPressSpeed;
  late final showControlDuration = Pref.enableLongShowControl
      ? const Duration(seconds: 30)
      : const Duration(seconds: 3);
  // 字幕
  late double subtitleFontScale = Pref.subtitleFontScale;
  late double subtitleFontScaleFS = Pref.subtitleFontScaleFS;
  late int subtitlePaddingH = Pref.subtitlePaddingH;
  int? tmpSubtitlePaddingB;
  late int subtitlePaddingB = Pref.subtitlePaddingB;
  int get effectiveSubtitlePaddingB => tmpSubtitlePaddingB ?? subtitlePaddingB;
  late double subtitleBgOpacity = Pref.subtitleBgOpacity;
  final bool showVipDanmaku = Pref.showVipDanmaku; // loop unswitching
  late double subtitleStrokeWidth = Pref.subtitleStrokeWidth;
  late int subtitleFontWeight = Pref.subtitleFontWeight;

  // settings
  late final showFSActionItem = Pref.showFSActionItem;
  late final enableShrinkVideoSize = Pref.enableShrinkVideoSize;
  late final darkVideoPage = Pref.darkVideoPage;
  late final enableSlideVolumeBrightness = Pref.enableSlideVolumeBrightness;
  late final enableSlideFS = Pref.enableSlideFS;
  late final enableScrollVolume = Pref.enableScrollVolume;
  late final enableDragSubtitle = Pref.enableDragSubtitle;
  late final fastForBackwardInSeconds = Pref.fastForBackwardDuration;
  late final fastForBackwardDuration = Duration(
    seconds: fastForBackwardInSeconds,
  );

  late final horizontalSeasonPanel = Pref.horizontalSeasonPanel;
  late final preInitPlayer = Pref.preInitPlayer;
  late final showRelatedVideo = Pref.showRelatedVideo;
  late final showVideoReply = Pref.showVideoReply;
  late final showBangumiReply = Pref.showBangumiReply;
  late final reverseFromFirst = Pref.reverseFromFirst;
  late final horizontalPreview = Pref.horizontalPreview;
  late final showDmChart = Pref.showDmChart;
  late final showViewPoints = Pref.showViewPoints;
  late final showFsScreenshotBtn = Pref.showFsScreenshotBtn;
  late final showFsLockBtn = Pref.showFsLockBtn;
  late final keyboardControl = Pref.keyboardControl;
  late final uiScale = Pref.uiScale;

  late final bool autoEnterFullScreen = Pref.autoEnterFullScreen;
  late final bool autoExitFullscreen = Pref.autoExitFullscreen;
  late final bool autoPlayEnable = Pref.autoPlayEnable;
  late final bool enableVerticalExpand = Pref.enableVerticalExpand;
  late final bool pipNoDanmaku = Pref.pipNoDanmaku;

  late final bool tempPlayerConf = Pref.tempPlayerConf;

  late int? cacheVideoQa = PlatformUtils.isMobile || Platform.isLinux
      ? null
      : Pref.defaultVideoQa;
  late int cacheAudioQa = Pref.defaultAudioQa;
  bool get enableHeart =>
      !isLive && !isFileSource && Accounts.heartbeat.isLogin && !Pref.historyPause;
  late final String? hwdec = Pref.enableHA ? Pref.hardwareDecoding : null;

  late final progressType = Pref.btmProgressBehavior;
  late final enableQuickDouble = Pref.enableQuickDouble;
  late final fullScreenGestureReverse = Pref.fullScreenGestureReverse;

  late final isRelative = Pref.useRelativeSlide;
  late final offset = isRelative
      ? Pref.sliderDuration / 100
      : Pref.sliderDuration * 1000;

  num get sliderScale => isRelative ? durationInMilliseconds * offset : offset;

  // 播放顺序相关
  late PlayRepeat playRepeat = Pref.playRepeat;

  TextStyle get subTitleStyle => TextStyle(
    height: 1.5,
    fontSize:
        16 * (isFullScreen.value ? subtitleFontScaleFS : subtitleFontScale),
    letterSpacing: 0.1,
    wordSpacing: 0.1,
    color: Colors.white,
    fontWeight:
        FontWeight.values[subtitleFontWeight.clamp(
          0,
          FontWeight.values.length - 1,
        )],
    backgroundColor: subtitleBgOpacity == 0
        ? null
        : Colors.black.withValues(alpha: subtitleBgOpacity),
  );

  late final Rx<SubtitleViewConfiguration> subtitleConfig = getSubConfig.obs;

  SubtitleViewConfiguration get getSubConfig {
    final subTitleStyle = this.subTitleStyle;
    return SubtitleViewConfiguration(
      style: subTitleStyle,
      strokeStyle: subtitleBgOpacity == 0 && subtitleStrokeWidth > 0
          ? subTitleStyle.copyWith(
              color: null,
              background: null,
              backgroundColor: null,
              foreground: Paint()
                ..color = Colors.black
                ..style = PaintingStyle.stroke
                ..strokeWidth = subtitleStrokeWidth,
            )
          : null,
      padding: EdgeInsets.only(
        left: subtitlePaddingH.toDouble(),
        right: subtitlePaddingH.toDouble(),
        bottom: subtitlePaddingB.toDouble(),
      ),
      textScaleFactor: 1,
    );
  }

  void updateSubtitleStyle() {
    subtitleConfig.value = getSubConfig;
  }

  void onUpdatePadding(EdgeInsets padding) {
    tmpSubtitlePaddingB = null;
    subtitlePaddingB = padding.bottom.round().clamp(0, 200);
    updateSubtitleStyle();
    putSubtitleSettings();
  }

  static PlPlayerController? get instance => _instance;

  static bool instanceExists() {
    return _instance != null;
  }

  static void setPlayCallBack(
    PlayCallback? playCallBack, {
    PlayOwner? playOwner,
  }) {
    _playCallBack = playCallBack;
    _playOwner = playOwner;
  }

  static PlayOwner? _playOwner;
  static PlayOwner? get playOwner => _playOwner;
  static PlayCallback? _playCallBack;

  static Future<void>? playIfExists() {
    return _playCallBack?.call();
  }

  // try to get PlayerStatus
  static PlayerStatus? getPlayerStatusIfExists() {
    return _instance?.playerStatus;
  }

  static Future<void>? pauseIfExists({
    bool notify = true,
    bool isInterrupt = false,
  }) {
    if (_instance?.playerStatus.isPlaying ?? false) {
      return _instance?.pause(notify: notify, isInterrupt: isInterrupt);
    }
    return null;
  }

  static Future<void>? seekToIfExists(Duration position) {
    final instance = _instance;
    if (instance == null || instance.isLive) return null;
    return instance.seekTo(position);
  }

  static double? getVolumeIfExists() {
    return _instance?.volume.value;
  }

  static Future<void>? setVolumeIfExists(
    double volumeNew, {
    bool showIndicator = true,
  }) {
    return _instance?.setVolume(volumeNew, showIndicator: showIndicator);
  }

  Box video = GStorage.video;
  bool _hydratedVideoPrefs = GStorage.isVideoReady;
  bool _userSetPlaybackSpeed = false;
  bool _userSetPlayRepeat = false;

  bool _visible = true;
  bool get visible => _visible;
  set visible(bool value) {
    if (_visible == value) return;
    _visible = value;
    if (value) {
      if (_playerCount > 0) {
        _startOrientationListener();
      }
    } else {
      _stopOrientationListener();
    }
  }

  DeviceOrientation? _orientation;
  late final checkIsAutoRotate =
      (Platform.isAndroid || PlatformUtils.isOhos) && mode != .gravity;
  StreamSubscription<OrientationParams>? _orientationListener;

  double get _currentShortestSide => DeviceUtils.size.shortestSide;

  bool get _shouldSkipAndroidOrientationLock {
    if (!Platform.isAndroid) return false;
    if (isPipMode || DeviceUtils.isChromeOS) return true;
    final size = DeviceUtils.size;
    if (size.isEmpty) return false;
    if (MaxScreenSize.isWindowMode(width: size.width, height: size.height)) {
      return true;
    }
    return DeviceUtils.sdkInt >= 36 && _currentShortestSide >= 600;
  }

  void _startOrientationListener() {
    if (_orientationListener != null ||
        !PlatformUtils.isMobile ||
        DeviceUtils.isChromeOS ||
        (Platform.isAndroid &&
            DeviceUtils.sdkInt >= 36 &&
            !AndroidHelper.isFoldable &&
            _currentShortestSide >= 600)) {
      return;
    }
    _orientationListener = NativeDeviceOrientationPlatform.instance
        .onOrientationChanged(
          checkIsAutoRotate: checkIsAutoRotate,
          angleDegrees: Platform.isAndroid || PlatformUtils.isOhos
              ? Pref.angleDegrees
              : null,
        )
        .listen(_onOrientationChanged);
  }

  void _stopOrientationListener() {
    _orientationListener?.cancel();
    _orientationListener = null;
  }

  DateTime? _lastFsTransitionAt;
  static const Duration _fsCooldown = Duration(milliseconds: 250);

  void _onOrientationChanged(OrientationParams param) {
    _orientation = param.orientation;
    if (!visible || _shouldSkipAndroidOrientationLock) return;
    if (controlsLock.value || _fsProcessing) return;
    if (_lastFsTransitionAt != null &&
        DateTime.now().difference(_lastFsTransitionAt!) < _fsCooldown) {
      return;
    }
    final orientation = param.orientation;
    final isFullScreen = this.isFullScreen.value;
    if (checkIsAutoRotate &&
        param.isAutoRotate != true &&
        (!isFullScreen ||
            _isVertical ||
            orientation == .portraitUp ||
            orientation == .portraitDown)) {
      return;
    }
    switch (orientation) {
      case .portraitUp:
        if (!horizontalScreen && !_isVertical && isFullScreen) {
          if (!isManualFS) {
            triggerFullScreen(status: false, orientation: orientation);
          }
        } else {
          portraitUpMode();
        }
      case .portraitDown:
        if (!horizontalScreen) return;
        portraitDownMode();
      case .landscapeLeft:
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          if (!horizontalScreen &&
              isFullScreen &&
              (_isVertical || mode == .vertical)) {
            return;
          }
          if (isFullScreen) _didChangeOrientationInFs = true;
          landscapeLeftMode();
        }
      case .landscapeRight:
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          if (!horizontalScreen &&
              isFullScreen &&
              (_isVertical || mode == .vertical)) {
            return;
          }
          if (isFullScreen) _didChangeOrientationInFs = true;
          landscapeRightMode();
        }
    }
  }

  // 添加一个私有构造函数
  PlPlayerController._() {
    _startOrientationListener();

    _onlyPlayAudioSub = onlyPlayAudio.listen((_) => syncWakeLock());

    if (Platform.isAndroid && autoPiP && PiliAndroidHelper.isPipAvailable) {
      if (DeviceUtils.sdkInt < 31) {
        final func = Runnable.implement($Runnable(run: _onUserLeaveHint));
        AndroidHelper$ToDart.onUserLeaveHint = func;
        func.release();
      } else {
        _isAutoEnterPip = true;
      }
    } else if (Platform.isIOS && autoPiP && IOSPipHelper.isAvailable) {
      _isAutoEnterPip = true;
    }
  }

  void _onUserLeaveHint() {
    if (playerStatus.isPlaying && _isCurrVideoPage) {
      enterPip();
    }
  }

  // 获取实例 传参
  static PlPlayerController getInstance({bool isLive = false}) {
    unawaited(GStorage.ensureVideoBox());
    if (PlatformUtils.isOhos) {
      unawaited(OhosPipHelper.init());
    }
    // 如果实例尚未创建，则创建一个新实例
    return (_instance ??= PlPlayerController._())
      ..isLive = isLive
      .._playerCount += 1;
  }

  int _sourceGen = 0;
  bool _processing = false;
  bool _ohosOpenedWithAutoPlay = false;
  bool get processing => _processing;
  bool get isStartingPlayback => _processing && _autoPlay;

  Future<void>? Function()? onRefreshSource;
  VoidCallback? onReapplySubtitles;

  static const int _maxSourceRefreshAttempts = 3;
  int _sourceRefreshAttempts = 0;
  DateTime? _lastSourceRefreshAt;
  int _sourceRefreshProgressAnchor = 0;
  bool _inSourceRefresh = false;
  int _sourceRefreshToken = 0;

  // offline
  bool get isFileSource => _hasDataSource && dataSource is FileSource;

  // 初始化资源
  Future<void> setDataSource(
    DataSource dataSource, {
    bool isLive = false,
    bool autoplay = true,
    // 初始化播放位置
    Duration? seekTo,
    // 初始化播放速度
    double speed = 1.0,
    int? width,
    int? height,
    Duration? duration,
    // 方向
    bool? isVertical,
    // 记录历史记录
    int? aid,
    String? bvid,
    int? cid,
    int? epid,
    int? seasonId,
    int? pgcType,
    VideoType? videoType,
    VoidCallback? onInit,
    Volume? volume,
    bool autoFullScreenFlag = false,
    int? rotate,
  }) async {
    final gen = ++_sourceGen;
    final isSameMediaReload =
        !isLive &&
        seekTo != null &&
        seekTo > Duration.zero &&
        _videoPlayerController != null &&
        _videoPlayerController!.current.isNotEmpty &&
        cid != null &&
        cid == this.cid &&
        bvid == _bvid;
    try {
      _processing = true;
      _ohosOpenedWithAutoPlay = false;
      final isRefreshOfSameSource =
          _inSourceRefresh &&
          this.isLive == isLive &&
          (isLive || (cid != null && cid == this.cid && bvid == _bvid));
      if (!isRefreshOfSameSource) {
        _sourceRefreshAttempts = 0;
        _lastSourceRefreshAt = null;
        _inSourceRefresh = false;
      }
      _sourceRefreshProgressAnchor = isLive ? 0 : (seekTo?.inSeconds ?? 0);
      this.isLive = isLive;
      _videoType = videoType ?? VideoType.ugc;
      this.width = width;
      this.height = height;
      this.dataSource = dataSource;
      _hasDataSource = true;
      _autoPlay = autoplay;
      // 初始化数据加载状态
      dataStatus.value = DataStatus.loading;
      // 初始化全屏方向
      _isVertical = isVertical ?? false;
      if (cid != this.cid) {
        while (dmState.length >= _maxDmStateEntries) {
          dmState.remove(dmState.first);
        }
      }
      _aid = aid;
      _bvid = bvid;
      this.cid = cid;
      _epid = epid;
      _seasonId = seasonId;
      _pgcType = pgcType;

      if (showSeekPreview) {
        _clearPreview();
      }
      cancelLongPressTimer();
      if (longPressStatus.value) {
        longPressStatus.value = false;
        _playbackSpeed.value = _preLongPressSpeed;
      }
      mountSeekBackwardButton.value = false;
      mountSeekForwardButton.value = false;
      isSeeking.value = false;
      seekToPos = null;
      hasToasted = false;
      if (!(PlatformUtils.isOhos && autoplay) &&
          _videoPlayerController != null &&
          _videoPlayerController!.state.playing) {
        await pause(notify: false);
      }

      if (_playerCount == 0 || gen != _sourceGen) {
        return;
      }
      // 配置Player 音轨、字幕等等
      await _createVideoController(
        dataSource,
        seekTo,
        volume,
        rotate,
        gen,
        exactStart: isSameMediaReload,
      );

      if (_playerCount == 0) {
        _removeListeners();
        _videoPlayerController?.dispose();
        _videoPlayerController = null;
        _videoController = null;
        return;
      }
      if (gen != _sourceGen) {
        return;
      }

      updateDuration(duration ?? _videoPlayerController!.state.duration);
      position.value = buffered.value = seekTo?.inSeconds ?? 0;

      dataStatus.value = .loaded;

      if (autoFullScreenFlag && autoEnterFullScreen) {
        triggerFullScreen(status: true);
      }

      await _initializePlayer();
      if (_playerCount == 0 || gen != _sourceGen) {
        return;
      }
      onInit?.call();
    } catch (err, stackTrace) {
      if (gen == _sourceGen) {
        _processing = false;
        dataStatus.value = DataStatus.error;
        _updatePlaybackState();
      }
      if (kDebugMode) {
        debugPrint(stackTrace.toString());
        debugPrint('plPlayer err:  $err');
      }
    } finally {
      if (gen == _sourceGen) {
        _processing = false;
      }
    }
  }

  String? shadersDirPath;
  Future<String> get copyShadersToExternalDirectory async {
    if (shadersDirPath != null) {
      return shadersDirPath!;
    }

    return shadersDirPath = await AssetUtils.getOrCopy(
      'assets/shaders',
      Assets.mpvAnime4KShaders.followedBy(Assets.mpvAnime4KShadersLite),
      path.join(appSupportDirPath, 'anime_shaders'),
    );
  }

  bool get isAnim => _pgcType == 1 || _pgcType == 4;
  late final Rx<SuperResolutionType> superResolutionType =
      (isAnim ? Pref.superResolutionType : SuperResolutionType.disable).obs;
  Future<void> setShader([SuperResolutionType? type, NativePlayer? pp]) async {
    if (type == null) {
      type = superResolutionType.value;
    } else {
      superResolutionType.value = type;
      if (isAnim && !tempPlayerConf) {
        setting.put(SettingBoxKey.superResolutionType, type.index);
      }
    }
    final player = pp ?? _videoPlayerController;
    if (player == null || player.disposed) return;
    switch (type) {
      case SuperResolutionType.disable:
        return player.command(const ['change-list', 'glsl-shaders', 'clr', '']);
      case SuperResolutionType.efficiency:
        final shadersDir = await copyShadersToExternalDirectory;
        if (player.disposed) return;
        return player.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            shadersDir,
            Assets.mpvAnime4KShadersLite,
          ),
        ]);
      case SuperResolutionType.quality:
        final shadersDir = await copyShadersToExternalDirectory;
        if (player.disposed) return;
        return player.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            shadersDir,
            Assets.mpvAnime4KShaders,
          ),
        ]);
    }
  }

  Future<Player> _initPlayer() async {
    assert(_videoPlayerController == null);
    ensureMediaKitInitialized();
    final locatorFuture = setupServiceLocator();
    if (!GStorage.isVideoReady) {
      await GStorage.ensureVideoBox();
    }
    if (!_hydratedVideoPrefs && GStorage.isVideoReady) {
      _hydratedVideoPrefs = true;
      video = GStorage.video;
      if (!_userSetPlaybackSpeed) {
        _playbackSpeed.value = Pref.playSpeedDefault;
      }
      _longPressSpeed.value = Pref.longPressSpeedDefault;
      speedList = Pref.speedList;
      if (!_userSetPlayRepeat) {
        playRepeat = Pref.playRepeat;
      }
      _prefFit =
          VideoFitType.values[Pref.cacheVideoFit.clamp(
            0,
            VideoFitType.values.length - 1,
          )];
    }
    if (PlatformUtils.isOhos) {
      unawaited(OhosPipHelper.init());
      PaintingBinding.instance.imageCache
        ..maximumSize = 90
        ..maximumSizeBytes = 28 << 20;
    } else if (Platform.isAndroid) {
      PaintingBinding.instance.imageCache
        ..maximumSize = 120
        ..maximumSizeBytes = 36 << 20;
    }
    final opt = {
      'video-sync': Pref.videoSync,
      if (Platform.isAndroid) 'ao': Pref.audioOutput,
    };
    final autosync = Pref.autosync;
    if (autosync != '0') {
      opt['autosync'] = autosync;
    }

    final player = await Player.create(
      configuration: PlayerConfiguration(
        logLevel: kDebugMode ? .warn : .error,
        options: opt,
      ),
    );

    try {
      // >100% 的音量走 af 增益+限幅，避免直接放大 mpv volume 导致削波
      await setVolumeCapped(
        player,
        PlatformUtils.isMobile ? Pref.playerVolume / 100 : volume.value,
      );

      assert(_videoController == null);

      _videoController = await VideoController.create(
        player,
        configuration: VideoControllerConfiguration(
          enableHardwareAcceleration: hwdec != null,
          androidAttachSurfaceAfterVideoParameters: false,
          hwdec: hwdec,
        ),
      );
    } catch (_) {
      _videoController = null;
      player.dispose();
      rethrow;
    }

    if (Platform.isAndroid) {
      // Avoid sizing the surface using mpv's idle window between media loads.
      player.setProperty('force-window', 'no');
    }

    player.setMediaHeader(
      userAgent: BrowserUa.pc,
      headers: const {'Referer': HttpString.baseUrl},
    );

    await locatorFuture;
    _startListeners(player);

    return player;
  }

  late final buffer = Pref.initBuffer(_playbackSpeed.value);
  late final liveBuffer = Pref.initLiveBuffer();

  Future<Player>? _initPlayerFuture;
  Timer? _errorRetryTimer;
  bool _errorRetryIsExternalAudio = false;
  DateTime? _lastErrorRetryAt;

  // 配置播放器
  Future<void> _createVideoController(
    DataSource dataSource,
    Duration? seekTo,
    Volume? volume,
    int? rotate,
    int gen, {
    bool exactStart = false,
  }) async {
    _errorRetryTimer?.cancel();
    _errorRetryTimer = null;
    _errorRetryIsExternalAudio = false;
    _lastErrorRetryAt = null;
    _lastPipAspectRatio = null;
    isBuffering.value = false;
    _heartDuration = 0;
    _heartSeekDirty = false;
    danmakuController?.clear();

    var player = _videoPlayerController;

    if (player == null) {
      final future = _initPlayerFuture ??= _initPlayer();
      try {
        player = await future;
      } finally {
        if (identical(_initPlayerFuture, future)) {
          _initPlayerFuture = null;
        }
      }
      if (_playerCount == 0) {
        _removeListeners();
        player.dispose();
        player = null;
        _videoController = null;
        return;
      }
      if (_videoPlayerController == null) {
        _videoPlayerController = player;
        if (isAnim && superResolutionType.value != .disable) {
          await setShader();
        }
      } else {
        player = _videoPlayerController!;
      }
      if (_playerCount == 0 || gen != _sourceGen) {
        return;
      }
    }

    final Map<String, String> extras = {
      if (dataSource is FileSource)
        'cache': 'no'
      else if (isLive)
        ...liveBuffer
      else
        ...buffer,
      'video-rotate': ?rotate?.toString(),
    };

    if (!PlatformUtils.isOhos) {
      if (dataSource is! FileSource) {
        player
          ..setProperty(
            'stream-lavf-o',
            'reconnect=1,reconnect_streamed=1,reconnect_delay_max=3',
          )
          ..setProperty('network-timeout', '10');
        if (!isLive) {
          final maxBytes = int.tryParse(extras['demuxer-max-bytes'] ?? '');
          if (maxBytes != null && maxBytes > 0) {
            final cappedBackBytes = min(maxBytes ~/ 2, 8 * 0x100000);
            extras['demuxer-max-back-bytes'] = cappedBackBytes.toString();
          }
        }
      } else {
        player.setProperty('stream-lavf-o', '');
      }
    }

    String video = dataSource.videoSource;
    final hasExternalAudio = dataSource.audioSource?.isNotEmpty ?? false;
    if (dataSource.audioSource case final audio? when (audio.isNotEmpty)) {
      if (onlyPlayAudio.value) {
        video = audio;
      } else {
        // dely_open need provide length
        video =
            ('edl://'
            '!no_chapters;'
            // '!delay_open,media_type=video;'
            '%${isFileSource ? utf8.encode(video).length : video.length}%$video;'
            '!new_stream;!no_chapters;'
            // '!delay_open,media_type=audio;'
            '%${isFileSource ? utf8.encode(audio).length : audio.length}%$audio');
      }
    }
    if (!isLive && (volume != null || hasExternalAudio)) {
      audioFilterExtras(volume, map: extras);
    }

    if (onlyPlayAudio.value) {
      extras['vid'] = 'no';
    }

    if (PlatformUtils.isOhos) {
      final hintW = width;
      final hintH = height;
      if (hintW != null && hintW > 0 && hintH != null && hintH > 0) {
        extras['bili-hint-width'] = hintW.toString();
        extras['bili-hint-height'] = hintH.toString();
      }
      extras['bili-is-live'] = isLive ? '1' : '0';
      extras['bili-exact-start'] = exactStart ? '1' : '0';
    }

    if (PlatformUtils.isOhos && dataSource is NetworkSource && !isLive) {
      if (onlyPlayAudio.value &&
          dataSource.audioSource != null &&
          dataSource.audioSource!.isNotEmpty) {
        final backups = BiliStreamEngine.backupUrlsFor(dataSource.audioSource!);
        if (backups.isNotEmpty) {
          extras['bili-video-backups'] = backups.join('\n');
        }
      } else {
        final vBackups = BiliStreamEngine.backupUrlsFor(dataSource.videoSource);
        if (vBackups.isNotEmpty) {
          extras['bili-video-backups'] = vBackups.join('\n');
        }
        if (dataSource.audioSource case final audio? when audio.isNotEmpty) {
          final aBackups = BiliStreamEngine.backupUrlsFor(audio);
          if (aBackups.isNotEmpty) {
            extras['bili-audio-backups'] = aBackups.join('\n');
          }
        }
      }
    }

    assert(!isLive || seekTo == null);
    BiliStreamEngine.applyMediaHeaders(player, dataSource);
    final openPlay = PlatformUtils.isOhos && _autoPlay;
    _ohosOpenedWithAutoPlay = openPlay;
    _inSourceRefresh = false;
    await player.open(
      Media(
        video,
        start: seekTo,
        extras: extras.isEmpty ? null : extras,
      ),
      play: openPlay,
    );
  }

  Future<void>? refreshPlayer() {
    if (isFileSource) {
      return null;
    }
    if (_videoPlayerController case final ctr?
        when (!ctr.disposed && ctr.current.isNotEmpty)) {
      var media = ctr.current.last;
      if (!isLive) media = media.copyWith(start: ctr.state.position);
      final gen = _sourceGen;
      return ctr.open(media, play: true).then((_) {
        if (_playerCount > 0 && gen == _sourceGen && !ctr.disposed) {
          onReapplySubtitles?.call();
        }
      });
    }
    return null;
  }

  Future<void>? _triggerSourceRefresh() {
    if (_playerCount == 0 || isFileSource) {
      return null;
    }
    if (_inSourceRefresh || _sourceRefreshAttempts >= _maxSourceRefreshAttempts) {
      return null;
    }
    final now = DateTime.now();
    if (_sourceRefreshAttempts > 0 && _lastSourceRefreshAt != null) {
      // Exponential backoff: 2s before 2nd attempt, 4s before 3rd attempt.
      final backoffMs = 1000 << _sourceRefreshAttempts;
      final elapsedMs = now.difference(_lastSourceRefreshAt!).inMilliseconds;
      if (elapsedMs < backoffMs) {
        final remainingMs = backoffMs - elapsedMs;
        if (_errorRetryTimer?.isActive != true) {
          _errorRetryTimer = Timer(
            Duration(milliseconds: remainingMs),
            () {
              _errorRetryTimer = null;
              _triggerSourceRefresh();
            },
          );
        }
        return null;
      }
    }
    _sourceRefreshAttempts++;
    _lastSourceRefreshAt = now;
    _sourceRefreshProgressAnchor = isLive ? 0 : position.value;

    final refreshFn = onRefreshSource;
    if (refreshFn != null) {
      final token = ++_sourceRefreshToken;
      _inSourceRefresh = true;
      final Future<void>? future;
      try {
        future = refreshFn();
      } catch (err) {
        if (_sourceRefreshToken == token) {
          _inSourceRefresh = false;
        }
        if (kDebugMode) {
          debugPrint('onRefreshSource failed: $err');
        }
        return null;
      }
      if (future == null) {
        if (_sourceRefreshToken == token) {
          _inSourceRefresh = false;
        }
        return null;
      }
      return future
          .catchError((Object err) {
            if (kDebugMode) {
              debugPrint('onRefreshSource async failed: $err');
            }
          })
          .whenComplete(() {
            if (_sourceRefreshToken == token) {
              _inSourceRefresh = false;
            }
          });
    }
    return refreshPlayer();
  }

  // 开始播放
  Future<void> _initializePlayer() async {
    if (_instance == null) return;
    // 设置倍速
    if (_videoPlayerController != null) {
      final speed = isLive ? 1.0 : playbackSpeed;
      if (_videoPlayerController!.state.rate != speed) {
        await setPlaybackSpeed(speed);
      }
    }
    _initVideoFit();

    // 自动播放
    if (_autoPlay) {
      playIfExists();
    }
    _ohosOpenedWithAutoPlay = false;
  }

  List<StreamSubscription>? _subscriptions;
  final Set<ValueChanged<Duration>> _positionListeners = {};
  List<ValueChanged<Duration>>? _positionListenersSnapshot;
  final Set<ValueChanged<PlayerStatus>> _statusListeners = {};

  Timer? _wakeLockTimer;
  bool _pendingPauseStateSync = false;
  (int, int)? _lastPipAspectRatio;

  void _startWakeLockTimer({bool syncStateOnExpire = true}) {
    _wakeLockTimer?.cancel();
    _pendingPauseStateSync = syncStateOnExpire;
    _wakeLockTimer = Timer(
      const Duration(milliseconds: 500),
      _stopWakeLock,
    );
  }

  void _stopWakeLockTimer() {
    _wakeLockTimer?.cancel();
    _wakeLockTimer = null;
    _pendingPauseStateSync = false;
  }

  void _stopWakeLock() {
    final shouldSyncState = _pendingPauseStateSync;
    _wakeLockTimer = null;
    _pendingPauseStateSync = false;
    WakelockPlus.disable().catchError((_) {});
    if (shouldSyncState) {
      _updatePlaybackState(debugLabel: 'onVideoPaused');
    }
  }

  /// Syncs screen wakelock with active foreground video playback.
  /// Audio-only ("听视频") and background audio-only sessions must not hold
  /// the screen awake.
  void syncWakeLock() {
    final shouldEnable =
        playerStatus.isPlaying &&
        !onlyPlayAudio.value &&
        !isBackgroundAudioOnly;
    final hadPendingPauseNotify =
        (_wakeLockTimer?.isActive ?? false) && _pendingPauseStateSync;
    _stopWakeLockTimer();
    if (shouldEnable) {
      WakelockPlus.enable().catchError((_) {});
    } else {
      WakelockPlus.disable().catchError((_) {});
      if (hadPendingPauseNotify) {
        _updatePlaybackState(debugLabel: 'onVideoPaused');
      }
    }
  }

  void _updatePlaybackState({Duration? position, String? debugLabel}) {
    final player = _videoPlayerController;
    if (player == null || player.disposed) return;
    if (_processing && _autoPlay && !playerStatus.isPlaying) return;
    videoPlayerServiceHandler?.onUpdateState(
      playerStatus,
      isBuffering.value,
      isLive,
      position: position ?? player.state.position,
      speed: playbackSpeed,
      debugLabel: debugLabel,
    );
    _updateIOSPip(position);
  }

  /// 播放事件监听
  void _startListeners(NativePlayer player) {
    assert(_subscriptions == null);
    if (player.disposed) return;
    final stream = player.stream;
    _subscriptions = [
      /// playing
      stream.playing.listen((bool playing) {
        if (player.disposed) return;
        if (playing) {
          playerStatus = playerStatusRx.value = .playing;
          _stopWakeLockTimer();
          _updatePlaybackState();
          syncWakeLock();

          if (_isAutoEnterPip) {
            if (_isCurrVideoPage) {
              enterPip(autoEnter: true);
            } else {
              _disableAutoEnterPip();
            }
          }
        } else {
          playerStatus = playerStatusRx.value = .paused;
          if (Platform.isAndroid && (isPipMode || !isSeeking.value)) {
            _updatePlaybackState(debugLabel: 'onVideoPaused');
            _startWakeLockTimer(syncStateOnExpire: false);
          } else {
            _startWakeLockTimer();
          }
          _disableAutoEnterPip();
          _updateIOSPip();
        }

        if (_statusListeners.isNotEmpty) {
          final status = playing ? PlayerStatus.playing : PlayerStatus.paused;
          for (final element in List.of(_statusListeners)) {
            element(status);
          }
        }

        final seconds = player.state.position.inSeconds;
        if (seconds != 0) {
          makeHeartBeat(seconds, type: .status, isManual: !playing);
        }
      }),

      ///completed
      stream.completed.listen((bool completed) {
        if (player.disposed) return;
        if (completed) {
          playerStatus = playerStatusRx.value = .completed;
          _startWakeLockTimer();

          if (_statusListeners.isNotEmpty) {
            for (final element in List.of(_statusListeners)) {
              element(.completed);
            }
          }

          makeHeartBeat(-1, type: .completed);
        }
      }),

      /// position
      stream.position.listen((Duration position) {
        if (player.disposed) return;
        final posInSeconds = position.inSeconds;

        if (posInSeconds != this.position.value) {
          if (posInSeconds == 0 && playerStatus.isPlaying) {
            _updatePlaybackState(position: position);
          }

          this.position.value = posInSeconds;

          if (_sourceRefreshAttempts > 0 &&
              playerStatus.isPlaying &&
              posInSeconds >= _sourceRefreshProgressAnchor + 2) {
            _sourceRefreshAttempts = 0;
            _lastSourceRefreshAt = null;
          }

          makeHeartBeat(posInSeconds);
        }

        if (_positionListeners.isNotEmpty) {
          final snapshot = _positionListenersSnapshot ??= List.of(
            _positionListeners,
            growable: false,
          );
          for (var i = 0; i < snapshot.length; i++) {
            snapshot[i](position);
          }
        }
      }),
      stream.duration.listen((Duration duration) {
        updateDuration(duration);
        _updateIOSPip();
      }),
      stream.buffer.listen((Duration buffer) {
        buffered.value = buffer.inSeconds;
      }),
      stream.buffering.listen((bool buffering) {
        isBuffering.value = buffering;
        if (!playerStatus.isCompleted) {
          if (playerStatus.isPlaying) {
            _stopWakeLockTimer();
          }
          _updatePlaybackState();
        }
      }),
      if (Platform.isAndroid)
        stream.size.listen(((int, int) size) {
          if (player.disposed) return;
          final (w, h) = size;
          if (w <= 0 || h <= 0) return;
          if (isPipMode ||
              (_isAutoEnterPip && _isCurrVideoPage && playerStatus.isPlaying)) {
            if (_lastPipAspectRatio != size) {
              _lastPipAspectRatio = size;
              PiliAndroidHelper.updatePipAspectRatio(w, h);
            }
          }
        }),
      if (kDebugMode)
        stream.log.listen(((PlayerLog log) {
          if (log.level == 'error' || log.level == 'fatal') {
            Utils.reportError(
              '${log.level}: ${log.prefix}: ${log.text}\n${player.state.playlist}',
              null,
            );
          } else {
            debugPrint(log.toString());
          }
        })),
      stream.error.listen((String event) {
        if (isFileSource && event.startsWith("Failed to open file")) {
          return;
        }
        if (isLive) {
          if (event.startsWith('tcp: ffurl_read returned ') ||
              event.startsWith("Failed to open https://") ||
              event.startsWith("Failed to open http://") ||
              event.startsWith("Can not open external file https://") ||
              event.startsWith("Can not open external file http://")) {
            if (_errorRetryTimer?.isActive == true ||
                _inSourceRefresh ||
                _sourceRefreshAttempts >= _maxSourceRefreshAttempts) {
              return;
            }
            _errorRetryIsExternalAudio = false;
            _errorRetryTimer = Timer(
              const Duration(milliseconds: 3000),
              () {
                _errorRetryTimer = null;
                _triggerSourceRefresh();
              },
            );
          }
          return;
        }
        if (event.startsWith("Failed to open https://") ||
            event.startsWith("Failed to open http://") ||
            event.startsWith("Can not open external file https://") ||
            event.startsWith("Can not open external file http://") ||
            //tcp: ffurl_read returned 0xdfb9b0bb
            //tcp: ffurl_read returned 0xffffff99
            event.startsWith('tcp: ffurl_read returned ')) {
          final isExternalAudioFailure =
              event.startsWith("Can not open external file https://") ||
              event.startsWith("Can not open external file http://");
          final isOhosOpenFailure =
              PlatformUtils.isOhos &&
              (event.startsWith("Failed to open https://") ||
                  event.startsWith("Failed to open http://") ||
                  event.startsWith('tcp: ffurl_read returned '));
          if (_errorRetryTimer?.isActive == true) {
            if (isExternalAudioFailure && !_errorRetryIsExternalAudio) {
              _errorRetryTimer?.cancel();
              _errorRetryTimer = null;
              _errorRetryIsExternalAudio = false;
            } else {
              return;
            }
          }
          final now = DateTime.now();
          final cooldownMs = isExternalAudioFailure
              ? 400
              : (PlatformUtils.isOhos ? 1200 : 1500);
          final elapsedMs = _lastErrorRetryAt == null
              ? cooldownMs
              : now.difference(_lastErrorRetryAt!).inMilliseconds;
          final baseDelayMs = isExternalAudioFailure
              ? 300
              : (isOhosOpenFailure ? 800 : 3000);
          final delayMs = elapsedMs < cooldownMs
              ? max(baseDelayMs, cooldownMs - elapsedMs)
              : baseDelayMs;
          _errorRetryIsExternalAudio = isExternalAudioFailure;
          _errorRetryTimer = Timer(
            Duration(milliseconds: delayMs),
            () {
              _errorRetryTimer = null;
              _errorRetryIsExternalAudio = false;
              _lastErrorRetryAt = DateTime.now();
              final ctr = _videoPlayerController;
              if (_playerCount == 0 || ctr == null || ctr.disposed) {
                return;
              }
              if (isExternalAudioFailure ||
                  (isOhosOpenFailure &&
                      (!playerStatus.isPlaying || isBuffering.value)) ||
                  (isBuffering.value &&
                      (buffered.value - position.value) <= 1)) {
                final gen = _sourceGen;
                var delegatedToFallback = false;
                final refreshFuture = BiliStreamEngine.failoverAndRefresh(
                  ctr,
                  dataSource,
                  event,
                  fallbackRefresh: () {
                    delegatedToFallback = true;
                    return _triggerSourceRefresh();
                  },
                  isLive: isLive,
                );
                if (refreshFuture != null) {
                  unawaited(
                    refreshFuture
                        .then((_) {
                          if (!delegatedToFallback &&
                              _playerCount > 0 &&
                              gen == _sourceGen &&
                              !ctr.disposed) {
                            onReapplySubtitles?.call();
                          }
                        })
                        .catchError((_) {}),
                  );
                }
              }
            },
          );
        } else if (event.startsWith('Could not open codec')) {
          SmartDialog.showToast('无法加载解码器, $event，可能会切换至软解');
        } else if (!onlyPlayAudio.value) {
          if (event.startsWith("error running") ||
              event.startsWith("Failed to open .") ||
              event.startsWith("Cannot open") ||
              event.startsWith("Can not open")) {
            return;
          }
          if (!kDebugMode) {
            Utils.reportError('$event\n${player.state.playlist}');
          }
          // SmartDialog.showToast('视频加载错误, $event');
        }
      }),
    ];
  }

  /// 移除事件监听
  void _removeListeners() {
    _subscriptions?.forEach((e) => e.cancel());
    _subscriptions?.clear();
    _subscriptions = null;
    _lastPipAspectRatio = null;
  }

  /// 跳转至指定位置
  Future<void> seekTo(Duration position, {bool precise = true}) async {
    if (_playerCount == 0 || isLive) return;
    if (position < Duration.zero) position = Duration.zero;

    _heartDuration = position.inSeconds;
    _heartSeekDirty = true;

    danmakuController?.clear();
    try {
      final player = _videoPlayerController;
      if (PlatformUtils.isOhos && !precise) {
        await (player?.platform as dynamic)?.seek(
          position,
          precise: false,
        );
      } else {
        await player?.seek(position);
      }
      _updatePlaybackState(position: position);
    } catch (e) {
      if (kDebugMode) debugPrint('seek failed: $e');
    }
  }

  void _syncDanmakuSpeed(double speed) {
    final controller = danmakuController;
    if (controller == null) return;
    try {
      controller.updateOption(
        controller.option.copyWith(
          duration: DanmakuOptions.danmakuDuration / speed,
          staticDuration: DanmakuOptions.danmakuStaticDuration / speed,
        ),
      );
    } catch (_) {}
  }

  /// 设置倍速
  Future<void> setPlaybackSpeed(double speed) async {
    if (!speed.isFinite || speed <= 0) return;
    if (!isLive) {
      _userSetPlaybackSpeed = true;
    }
    if (speed != playbackSpeed) {
      lastPlaybackSpeed = playbackSpeed;
    }

    if (speed == _videoPlayerController?.state.rate) {
      if (!isLive && _playbackSpeed.value != speed) {
        _playbackSpeed.value = speed;
      }
      _syncDanmakuSpeed(speed);
      return;
    }

    await _videoPlayerController?.setRate(speed);
    if (!isLive) _playbackSpeed.value = speed;
    _updatePlaybackState();
    _syncDanmakuSpeed(speed);
  }

  /// 播放视频
  Future<void> play({bool repeat = false, bool hideControls = true}) async {
    if (_playerCount == 0) return;
    final gen = _sourceGen;
    final skipRedundantPlay = _ohosOpenedWithAutoPlay && !repeat;
    _ohosOpenedWithAutoPlay = false;
    // 播放时自动隐藏控制条
    if (hideControls) controls = false;
    // repeat为true，将从头播放
    if (repeat) {
      await seekTo(Duration.zero);
      if (_playerCount == 0 || gen != _sourceGen) return;
    }

    final granted = await audioSessionHandler?.setActive(true);
    if (_playerCount == 0 || gen != _sourceGen) return;
    if (PlatformUtils.isMobile && granted == false) {
      if (skipRedundantPlay ||
          (_videoPlayerController?.state.playing ?? false)) {
        await _videoPlayerController?.pause();
      }
      if (_playerCount == 0 || gen != _sourceGen) return;
      playerStatus = playerStatusRx.value = .paused;
      return;
    }

    final player = _videoPlayerController;
    if (!skipRedundantPlay ||
        player == null ||
        !player.state.playing ||
        player.state.completed) {
      await player?.play();
    }
    if (_playerCount == 0 || gen != _sourceGen) return;

    playerStatus = playerStatusRx.value = .playing;
  }

  /// 暂停播放
  Future<void> pause({bool notify = true, bool isInterrupt = false}) async {
    final gen = _sourceGen;
    _ohosOpenedWithAutoPlay = false;
    await _videoPlayerController?.pause();
    if (gen != _sourceGen) return;
    playerStatus = playerStatusRx.value = .paused;

    // 主动暂停时让出音频焦点
    if (!isInterrupt) {
      audioSessionHandler?.setActive(false);
    }
  }

  bool tripling = false;

  /// 隐藏控制条
  void hideTaskControls() {
    _timer?.cancel();
    if (_playerCount == 0) {
      _timer = null;
      return;
    }
    _timer = Timer(showControlDuration, () {
      if (!isSeeking.value && !tripling && hoverDx == null) {
        controls = false;
      }
      _timer = null;
    });
  }

  void onSeekStart(int seekFrom) {
    seekPosition.value = seekFrom;
    isSeeking.value = true;
  }

  void onSeekEnd() {
    hidePreviewIfNeeded();
    hasToasted = false;
    isSeeking.value = false;
    hideTaskControls();
  }

  final RxBool volumeIndicator = false.obs;
  Timer? volumeTimer;
  Timer? _volumeInterceptTimer;
  bool volumeInterceptEventStream = false;

  void cancelVolumeTimers() {
    volumeTimer?.cancel();
    volumeTimer = null;
    _volumeInterceptTimer?.cancel();
    _volumeInterceptTimer = null;
  }

  final double maxVolume = PlatformUtils.isDesktop ? Pref.maxVolume : 1.0;
  Future<void> setVolume(double volume, {bool showIndicator = true}) async {
    if (this.volume.value != volume) {
      this.volume.value = volume;
      try {
        if (PlatformUtils.isDesktop) {
          await setVolumeCapped(_videoPlayerController, volume);
        } else {
          FlutterVolumeController.updateShowSystemUI(false);
          await FlutterVolumeController.setVolume(volume);
        }
      } catch (err) {
        if (kDebugMode) debugPrint(err.toString());
      }
    }
    if (showIndicator) {
      volumeIndicator.value = true;
    }
    volumeInterceptEventStream = true;
    _volumeInterceptTimer?.cancel();
    _volumeInterceptTimer = Timer(
      Duration(milliseconds: PlatformUtils.isOhos ? 400 : 200),
      () {
        volumeInterceptEventStream = false;
      },
    );
    volumeTimer?.cancel();
    volumeTimer = Timer(const Duration(milliseconds: 700), () {
      volumeIndicator.value = false;
      if (PlatformUtils.isDesktop) {
        setting.put(SettingBoxKey.desktopVolume, volume.toPrecision(3));
      }
    });
  }

  /// Toggle Change the videofit accordingly
  void toggleVideoFit(VideoFitType value) {
    _prefFit = videoFit.value = value;
    video.put(VideoBoxKey.cacheVideoFit, value.index);
  }

  /// 读取fit
  var _prefFit =
      VideoFitType.values[Pref.cacheVideoFit.clamp(
        0,
        VideoFitType.values.length - 1,
      )];
  void _initVideoFit() {
    if (_prefFit == .fill && _isVertical) {
      videoFit.value = .contain;
    } else {
      videoFit.value = _prefFit;
    }
  }

  /// 设置后台播放
  void setBackgroundPlay(bool val) {
    videoPlayerServiceHandler?.enableBackgroundPlay = val;
    if (!tempPlayerConf) {
      setting.put(SettingBoxKey.enableBackgroundPlay, val);
    }
  }

  set controls(bool visible) {
    showControls.value = visible;
    _timer?.cancel();
    if (visible) {
      hideTaskControls();
    }
  }

  Timer? longPressTimer;
  void cancelLongPressTimer() {
    longPressTimer?.cancel();
    longPressTimer = null;
  }

  double _preLongPressSpeed = 1.0;

  /// 设置长按倍速状态 live模式下禁用
  Future<void> setLongPressStatus(bool val) async {
    if (val && (isLive || controlsLock.value)) {
      return;
    }
    if (longPressStatus.value == val) {
      return;
    }
    if (val) {
      if (playerStatus.isPlaying) {
        _preLongPressSpeed = playbackSpeed;
        lastPlaybackSpeed = _preLongPressSpeed;
        longPressStatus.value = true;
        HapticFeedback.lightImpact();
        final speed = enableAutoLongPressSpeed
            ? _preLongPressSpeed * 2
            : longPressSpeed;
        await setPlaybackSpeed(speed);
        if (!longPressStatus.value) {
          await setPlaybackSpeed(isLive ? 1.0 : _preLongPressSpeed);
        }
      }
    } else {
      // if (kDebugMode) debugPrint('$playbackSpeed');
      longPressStatus.value = false;
      await setPlaybackSpeed(isLive ? 1.0 : _preLongPressSpeed);
    }
  }

  bool get isCompleted {
    // The overlay can rebuild before the native player exists or after disposal.
    final player = _videoPlayerController;
    if (player == null || player.disposed) return false;
    return player.state.completed ||
        (durationInMilliseconds > 0 &&
            durationInMilliseconds - player.state.position.inMilliseconds <=
                50);
  }

  void toggleDanmaku() {
    final newVal = !enableShowDanmakuAdaptive.value;
    enableShowDanmakuAdaptive.value = newVal;
    if (!newVal) {
      danmakuController?.clear();
    }
    if (!tempPlayerConf) {
      setting.put(
        isLive
            ? SettingBoxKey.enableShowLiveDanmaku
            : SettingBoxKey.enableShowDanmaku,
        newVal,
      );
    }
  }

  // 双击播放、暂停
  Future<void> onDoubleTapCenter() async {
    final player = _videoPlayerController;
    if (player == null || player.disposed) return;
    if (!isLive && isCompleted) {
      await seekTo(Duration.zero);
      if (_videoPlayerController != player || player.disposed) return;
      await play(hideControls: false);
    } else if (player.state.playing) {
      await pause();
    } else {
      await play(hideControls: false);
    }
  }

  final RxBool mountSeekBackwardButton = false.obs;
  final RxBool mountSeekForwardButton = false.obs;

  void onDoubleTapSeekBackward() {
    mountSeekBackwardButton.value = true;
  }

  void onDoubleTapSeekForward() {
    mountSeekForwardButton.value = true;
  }

  void onForward(Duration duration) {
    final player = _videoPlayerController;
    if (player == null || player.disposed) return;
    onForwardBackward(player.state.position + duration);
  }

  void onBackward(Duration duration) {
    final player = _videoPlayerController;
    if (player == null || player.disposed) return;
    onForwardBackward(player.state.position - duration);
  }

  void multiBackwardStart([_]) {
    if (!isSeeking.value) {
      seekPosition.value = position.value;
      isSeeking.value = true;
    }
    seekPosition.value = max(0, seekPosition.value - fastForBackwardInSeconds);
  }

  void multiBackwardEnd() {
    if (isSeeking.value) {
      isSeeking.value = false;
      onForwardBackward(Duration(seconds: seekPosition.value));
    } else {
      onBackward(fastForBackwardDuration);
    }
  }

  void onForwardBackward(Duration duration) {
    final player = _videoPlayerController;
    if (player == null || player.disposed) return;
    final maxDur = player.state.duration > Duration.zero
        ? player.state.duration
        : Duration(milliseconds: max(0, durationInMilliseconds));
    final target = duration.clamp(Duration.zero, maxDur);
    position.value = target.inSeconds;
    seekTo(target, precise: false).whenComplete(() {
      if (_videoPlayerController == player && !player.disposed) {
        play();
      }
    });
  }

  void doubleTapFuc(DoubleTapType type) {
    if (!enableQuickDouble) {
      onDoubleTapCenter();
      return;
    }
    switch (type) {
      case DoubleTapType.left:
        // 双击左边区域 👈
        onDoubleTapSeekBackward();
        break;
      case DoubleTapType.center:
        onDoubleTapCenter();
        break;
      case DoubleTapType.right:
        // 双击右边区域 👈
        onDoubleTapSeekForward();
        break;
    }
  }

  /// 关闭控制栏
  void onLockControl(bool val) {
    feedBack();
    if (val) {
      cancelLongPressTimer();
      if (longPressStatus.value) {
        setLongPressStatus(false);
      }
      mountSeekBackwardButton.value = false;
      mountSeekForwardButton.value = false;
      if (isSeeking.value) {
        hidePreviewIfNeeded();
      }
      hasToasted = false;
      isSeeking.value = false;
      seekToPos = null;
    }
    controlsLock.value = val;
    if (!val && showControls.value) {
      showControls.refresh();
    }
    controls = !val;
  }

  void _setFullScreen(bool val) {
    isFullScreen.value = val;
    updateSubtitleStyle();
  }

  double screenRatio = 0.0;
  bool isManualFS = true;
  late final FullScreenMode mode = Pref.fullScreenMode;
  late final horizontalScreen = GlobalData().horizontalScreen;
  late final removeSafeArea = Pref.removeSafeArea;

  bool _didChangeOrientationInFs = false;

  Future<void>? changeOrientation({
    required bool isVertical,
    DeviceOrientation? orientation,
    bool force = false,
  }) {
    if (_shouldSkipAndroidOrientationLock) {
      return null;
    }
    if (orientation == null && (mode == .none || mode == .gravity)) {
      return null;
    }
    _didChangeOrientationInFs = true;
    if (orientation == null &&
        (mode == .vertical ||
            (mode == .auto && isVertical) ||
            (mode == .ratio && (isVertical || screenRatio < kScreenRatio)))) {
      return portraitUpMode(force: force);
    } else {
      // https://github.com/flutter/flutter/issues/73651
      // https://github.com/flutter/flutter/issues/183708
      if (Platform.isAndroid || PlatformUtils.isOhos) {
        if ((orientation ?? _orientation) == .landscapeRight) {
          return landscapeRightMode(force: force);
        } else {
          return landscapeLeftMode(force: force);
        }
      } else {
        if (orientation == .landscapeLeft) {
          return landscapeLeftMode(force: force);
        } else {
          return landscapeRightMode(force: force);
        }
      }
    }
  }

  // 全屏
  bool _fsProcessing = false;
  bool _pendingOrientationResetAfterPip = false;

  void flushPendingOrientationResetAfterPip() {
    if (!_pendingOrientationResetAfterPip || isPipMode) return;
    _pendingOrientationResetAfterPip = false;
    if (_playerCount > 0 && !isFullScreen.value && PlatformUtils.isMobile) {
      resetScreenRotation(force: true);
    }
  }

  void exitFullScreenForRoutePush() {
    if (_playerCount == 0 ||
        isDesktopPip ||
        !isFullScreen.value ||
        _fsProcessing) {
      return;
    }
    final didChangeOrientation = _didChangeOrientationInFs;
    _didChangeOrientationInFs = false;
    controlsLock.value = false;
    if (PlatformUtils.isMobile) {
      if (!removeSafeArea) {
        showSystemBar(force: true);
      }
      if (mode != .none || didChangeOrientation) {
        if (isPipMode) {
          _pendingOrientationResetAfterPip = true;
        } else if (!_shouldSkipAndroidOrientationLock) {
          _pendingOrientationResetAfterPip = false;
          resetScreenRotation(force: true);
        }
      }
    } else {
      exitDesktopFullScreen();
    }
    _setFullScreen(false);
    _lastFsTransitionAt = DateTime.now();
  }

  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async {
    if (_playerCount == 0 || isDesktopPip) return;
    if (isFullScreen.value == status) return;

    if (_fsProcessing) return;
    _fsProcessing = true;
    this.isManualFS = isManualFS;
    try {
      if (status) {
        _didChangeOrientationInFs = false;
        _pendingOrientationResetAfterPip = false;
        if (PlatformUtils.isMobile) {
          await hideSystemBar(force: true);
          if (_playerCount == 0 || !visible) return;
          if (!_shouldSkipAndroidOrientationLock) {
            await changeOrientation(
              isVertical: isVertical,
              orientation: orientation,
              force: true,
            );
          }
        } else {
          enterDesktopFullScreen(inAppFullScreen: inAppFullScreen);
        }
      } else {
        final didChangeOrientation = _didChangeOrientationInFs;
        _didChangeOrientationInFs = false;
        if (PlatformUtils.isMobile) {
          if (!removeSafeArea) {
            await showSystemBar(force: true);
            if (_playerCount == 0) return;
          }
          if (orientation == null && mode == .none && !didChangeOrientation) {
            return;
          }
          if (isPipMode) {
            _pendingOrientationResetAfterPip = true;
          } else if (!_shouldSkipAndroidOrientationLock) {
            _pendingOrientationResetAfterPip = false;
            await resetScreenRotation(force: true);
          }
        } else {
          exitDesktopFullScreen();
        }
      }
    } finally {
      if (_playerCount == 0 || (status && !visible)) {
        _didChangeOrientationInFs = false;
        if (status) {
          if (PlatformUtils.isMobile) {
            if (!removeSafeArea) {
              showSystemBar(force: true);
            }
            if (!_shouldSkipAndroidOrientationLock) {
              resetScreenRotation(force: true);
            }
          } else {
            exitDesktopFullScreen();
          }
          if (_playerCount > 0) {
            _setFullScreen(false);
          }
        }
      } else {
        _setFullScreen(status);
      }
      _lastFsTransitionAt = DateTime.now();
      _fsProcessing = false;
    }
  }

  void addPositionListener(ValueChanged<Duration> listener) {
    if (_playerCount == 0) return;
    if (_positionListeners.add(listener)) {
      _positionListenersSnapshot = null;
    }
  }

  void removePositionListener(ValueChanged<Duration> listener) {
    if (_positionListeners.remove(listener)) {
      _positionListenersSnapshot = null;
    }
  }

  void clearPositionListeners() {
    _positionListeners.clear();
    _positionListenersSnapshot = null;
  }

  void addStatusLister(ValueChanged<PlayerStatus> listener) {
    if (_playerCount == 0) return;
    _statusListeners.add(listener);
  }

  void removeStatusLister(ValueChanged<PlayerStatus> listener) =>
      _statusListeners.remove(listener);

  // 记录播放记录
  Future<void>? makeHeartBeat(
    int progress, {
    HeartBeatType type = .playing,
    bool isManual = false,
    dynamic aid,
    dynamic bvid,
    dynamic cid,
    dynamic epid,
    dynamic seasonId,
    dynamic pgcType,
    VideoType? videoType,
  }) {
    if (isLive ||
        !enableHeart ||
        progress == 0 ||
        (playerStatus.isPaused && !isManual)) {
      return null;
    }

    Future<void> send() {
      _heartSeekDirty = false;
      return VideoHttp.heartBeat(
        aid: aid ?? _aid,
        bvid: bvid ?? _bvid,
        cid: cid ?? this.cid,
        progress: progress,
        epid: epid ?? _epid,
        seasonId: seasonId ?? _seasonId,
        subType: pgcType ?? _pgcType,
        videoType: videoType ?? _videoType,
      );
    }

    switch (type) {
      case .playing:
        if (progress - _heartDuration >= 5) {
          _heartDuration = progress;
          return send();
        }
      case .status:
        if (_heartSeekDirty || (progress - _heartDuration).abs() >= 2) {
          _heartDuration = progress;
          return send();
        }
      case .completed:
        if (playerStatus.isCompleted &&
            (durationInMilliseconds - positionInMilliseconds) <= 1000) {
          progress = -1;
        }
        return send();
    }
    return null;
  }

  void setPlayRepeat(PlayRepeat type) {
    _userSetPlayRepeat = true;
    playRepeat = type;
    if (!tempPlayerConf) video.put(VideoBoxKey.playRepeat, type.index);
  }

  void putSubtitleSettings() {
    setting.putAllNE({
      SettingBoxKey.subtitleFontScale: subtitleFontScale,
      SettingBoxKey.subtitleFontScaleFS: subtitleFontScaleFS,
      SettingBoxKey.subtitlePaddingH: subtitlePaddingH,
      SettingBoxKey.subtitlePaddingB: effectiveSubtitlePaddingB,
      SettingBoxKey.subtitleBgOpacity: subtitleBgOpacity,
      SettingBoxKey.subtitleStrokeWidth: subtitleStrokeWidth,
      SettingBoxKey.subtitleFontWeight: subtitleFontWeight,
    });
  }

  bool _isCloseAll = false;
  bool get isCloseAll => _isCloseAll;

  Future<void>? resetScreenRotation({bool force = false}) {
    if (_shouldSkipAndroidOrientationLock) {
      return null;
    }
    if (horizontalScreen) {
      return fullMode(force: force);
    } else {
      return portraitUpMode(force: force);
    }
  }

  void onCloseAll() {
    _isCloseAll = true;
    if (PlatformUtils.isDesktop) exitDesktopFullScreen();
    dispose();
    Get.until((route) => route.isFirst);
  }

  void dispose() {
    // 每次减1，最后销毁
    cancelLongPressTimer();
    if (!_isCloseAll && _playerCount > 1) {
      if (longPressStatus.value) {
        setLongPressStatus(false);
      }
      if (isFullScreen.value) {
        showSystemBar(force: true);
        _setFullScreen(false);
        resetScreenRotation(force: true);
        _didChangeOrientationInFs = false;
      }
      _disableAutoEnterPip();
      controlsLock.value = false;
      showControls.value = false;
      mountSeekBackwardButton.value = false;
      mountSeekForwardButton.value = false;
      isSeeking.value = false;
      seekToPos = null;
      hasToasted = false;
      volumeIndicator.value = false;
      volumeInterceptEventStream = false;
      cancelVolumeTimers();
      showBrightnessStatus.value = false;
      onRefreshSource = null;
      onReapplySubtitles = null;
      _sourceRefreshAttempts = 0;
      _lastSourceRefreshAt = null;
      _inSourceRefresh = false;
      _sourceRefreshToken++;
      _errorRetryTimer?.cancel();
      _errorRetryTimer = null;
      _errorRetryIsExternalAudio = false;
      _lastErrorRetryAt = null;
      _lastPipAspectRatio = null;
      _playerCount -= 1;
      _heartDuration = 0;
      _heartSeekDirty = false;
      return;
    }

    _didChangeOrientationInFs = false;
    _pendingOrientationResetAfterPip = false;
    onRefreshSource = null;
    onReapplySubtitles = null;
    _sourceRefreshAttempts = 0;
    _lastSourceRefreshAt = null;
    _inSourceRefresh = false;
    _sourceRefreshToken++;
    _heartDuration = 0;
    _heartSeekDirty = false;
    resetScreenRotation(force: true);
    final wasFullScreen = isFullScreen.value;
    if (wasFullScreen) {
      showSystemBar(force: true);
      _setFullScreen(false);
    }
    controlsLock.value = false;
    showControls.value = false;
    onlyPlayAudio.value = false;

    longPressStatus.value = false;
    mountSeekBackwardButton.value = false;
    mountSeekForwardButton.value = false;
    isSeeking.value = false;
    seekToPos = null;
    hasToasted = false;
    volumeIndicator.value = false;
    volumeInterceptEventStream = false;
    cancelVolumeTimers();
    showBrightnessStatus.value = false;
    usedAppBrightnessFallback = false;

    _playerCount = 0;
    _sourceGen++;
    _ohosOpenedWithAutoPlay = false;
    if (PlatformUtils.isDesktop && isDesktopPip) {
      exitDesktopPip();
    }
    if (removeSafeArea && !wasFullScreen) {
      showSystemBar(force: true);
    }
    danmakuController = null;
    _stopOrientationListener();
    _disableAutoEnterPip();
    setPlayCallBack(null);
    dmState.clear();
    if (showSeekPreview) {
      _clearPreview();
    }
    if (Platform.isAndroid) {
      AndroidHelper$ToDart.onUserLeaveHint = null;
      PaintingBinding.instance.imageCache
        ..maximumSize = 250
        ..maximumSizeBytes = 64 << 20;
    } else if (Platform.isIOS) {
      IOSPipHelper.dispose();
    } else if (PlatformUtils.isOhos) {
      OhosPipHelper.stop();
      PaintingBinding.instance.imageCache
        ..maximumSize = 150
        ..maximumSizeBytes = 48 << 20;
    }
    _timer?.cancel();
    _timer = null;
    _errorRetryTimer?.cancel();
    _errorRetryTimer = null;
    _errorRetryIsExternalAudio = false;
    _lastErrorRetryAt = null;
    _onlyPlayAudioSub?.cancel();
    _onlyPlayAudioSub = null;
    isBackgroundAudioOnly = false;
    // _position.close();
    // _playerEventSubs?.cancel();
    // _sliderPosition.close();
    // _sliderTempPosition.close();
    // _isSliderMoving.close();
    // _duration.close();
    // _buffered.close();
    // _showControls.close();
    // _controlsLock.close();

    // playerStatus.close();
    // dataStatus.close();

    if (PlatformUtils.isDesktop && isAlwaysOnTop.value) {
      WindowController.instance.window?.isAlwaysOnTop = false;
    }

    _removeListeners();
    clearPositionListeners();
    _statusListeners.clear();
    _stopWakeLockTimer();
    WakelockPlus.disable().catchError((_) {});
    audioSessionHandler?.setActive(false);
    if (kDebugMode) {
      debugPrint('dispose player');
    }
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
    _videoController = null;
    _instance = null;
    videoPlayerServiceHandler?.clear();
  }

  static void updatePlayCount() {
    if (_instance?._playerCount == 1) {
      _instance?.dispose();
    } else if ((_instance?._playerCount ?? 0) > 1) {
      _instance!._playerCount -= 1;
    }
  }

  void setContinuePlayInBackground() {
    continuePlayInBackground.toggle();
    if (!tempPlayerConf) {
      setting.put(
        SettingBoxKey.continuePlayInBackground,
        continuePlayInBackground.value,
      );
    }
    videoPlayerServiceHandler?.syncOhosBackgroundAudio();
  }

  static const int _maxPreviewCacheEntries = 4;
  static const Duration _videoShotRetryCooldown = Duration(seconds: 5);
  int _previewGen = 0;
  int get previewGen => _previewGen;

  late final Map<String, ui.Image?> previewCache = {};
  LoadingState<VideoShotData>? videoShot;
  DateTime? _videoShotRetryAfter;
  double? hoverDx;
  late final RxBool showPreview = false.obs;
  late final showSeekPreview = Pref.showSeekPreview;
  late final previewIndex = RxnInt();

  ui.Image? getPreviewImage(String url) {
    final image = previewCache[url];
    if (image != null) {
      if (image.debugDisposed) {
        previewCache.remove(url);
        return null;
      }
      previewCache.remove(url);
      previewCache[url] = image;
      return image.clone();
    }
    return null;
  }

  bool storePreviewImage(
    String url,
    ui.Image image,
    int gen, {
    bool retainHandle = false,
  }) {
    if (gen != _previewGen || _playerCount == 0 || image.debugDisposed) {
      if (!retainHandle && !image.debugDisposed) {
        image.dispose();
      }
      return false;
    }
    final stored = retainHandle ? image.clone() : image;
    final existing = previewCache.remove(url);
    if (existing != null && !identical(existing, stored)) {
      existing.dispose();
    }
    previewCache[url] = stored;
    int loadedCount = 0;
    for (final v in previewCache.values) {
      if (v != null) loadedCount++;
    }
    if (loadedCount > _maxPreviewCacheEntries) {
      final toRemove = <String>[];
      for (final entry in previewCache.entries) {
        if (entry.key == url) continue;
        if (entry.value != null) {
          toRemove.add(entry.key);
          loadedCount--;
          if (loadedCount <= _maxPreviewCacheEntries) break;
        }
      }
      for (final key in toRemove) {
        previewCache.remove(key)?.dispose();
      }
    }
    return true;
  }

  void updatePreviewIndex(int seconds) {
    if (videoShot == null || videoShot is Error) {
      final retryAfter = _videoShotRetryAfter;
      if (retryAfter != null && DateTime.now().isBefore(retryAfter)) {
        return;
      }
      _videoShotRetryAfter = null;
      videoShot = LoadingState.loading();
      getVideoShot();
      return;
    }
    if (videoShot case Success(:final response)) {
      showPreview.value = true;
      final idxList = response.index;
      int lo = 0;
      int hi = idxList.length;
      while (lo < hi) {
        final mid = (lo + hi) >>> 1;
        if (idxList[mid] <= seconds) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      final index = lo > 2 ? lo - 2 : 0;
      if (previewIndex.value != index) {
        previewIndex.value = index;
      } else if (hoverDx != null) {
        previewIndex.refresh();
      }
    }
  }

  void hidePreviewIfNeeded() {
    if (showSeekPreview) {
      hidePreview();
    }
  }

  void hidePreview() {
    hoverDx = null;
    showPreview.value = false;
  }

  void _clearPreview() {
    _previewGen++;
    hidePreview();
    previewIndex.value = null;
    videoShot = null;
    _videoShotRetryAfter = null;
    for (final i in previewCache.values) {
      i?.dispose();
    }
    previewCache.clear();
  }

  Future<void> getVideoShot() async {
    final gen = _previewGen;
    final currentBvid = _bvid;
    final currentCid = cid;
    if (currentBvid == null || currentCid == null) {
      if (gen == _previewGen) {
        videoShot = null;
      }
      return;
    }
    final res = await VideoHttp.videoshot(bvid: currentBvid, cid: currentCid);
    if (gen == _previewGen && _playerCount > 0) {
      videoShot = res;
      if (res is Success<VideoShotData>) {
        _videoShotRetryAfter = null;
        if (isSeeking.value || hoverDx != null) {
          updatePreviewIndex(seekPosition.value);
        }
      } else if (res is Error) {
        _videoShotRetryAfter = DateTime.now().add(_videoShotRetryCooldown);
      }
    }
  }

  int _screenshotState = 0;
  Future<void> takeScreenshot() async {
    if (_screenshotState > 0) return;
    _screenshotState = 1;
    ui.Image? image;
    Future<void>? savingFuture;
    try {
      SmartDialog.showToast('截图中');
      image = await videoPlayerController?.screenshot();
      if (image != null) {
        final capturedImage = image;
        final dialogContext = Get.context;
        if (dialogContext == null || !dialogContext.mounted) return;
        SmartDialog.showToast('点击弹窗或按 Enter 保存截图');
        await showDialog(
          context: dialogContext,
          requestFocus: true,
          builder: (context) {
            Future<void> save() {
              if (_screenshotState > 1) return savingFuture ?? Future.value();
              _screenshotState = 2;
              return savingFuture = () async {
                final bytes = await capturedImage.toByteData(format: .png);
                if (bytes != null) {
                  final time = DurationUtils.formatDuration(
                    positionInMilliseconds / 1000,
                  ).replaceAll(':', '-');
                  ImageUtils.saveByteImg(
                    bytes: bytes.buffer.asUint8List(),
                    fileName: 'screenshot_${cid}_$time',
                  );
                } else {
                  SmartDialog.showToast('保存失败');
                }
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              }();
            }

            return Focus(
              autofocus: true,
              onKeyEvent: (node, event) {
                if (event is KeyDownEvent) {
                  final key = event.logicalKey;
                  if (key == .keyS || key == .enter || key == .numpadEnter) {
                    save();
                    return .handled;
                  }
                }
                return .ignored;
              },
              child: GestureDetector(
                onTap: save,
                child: Builder(
                  builder: (context) {
                    final cs = ColorScheme.of(context);
                    return ScreenshotLayout(
                      color: cs.surface == Colors.black
                          ? cs.surfaceContainerHigh
                          : cs.onInverseSurface,
                      child: RawImage(image: capturedImage),
                    );
                  },
                ),
              ),
            );
          },
        );
      } else {
        SmartDialog.showToast('截图失败');
      }
    } finally {
      try {
        await savingFuture;
      } catch (_) {}
      image?.dispose();
      _screenshotState = 0;
    }
  }

  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (didPop) {
      if (playerStatus.isPlaying) {
        pause();
      }

      setPlayCallBack(null);

      if ((Platform.isAndroid || PlatformUtils.isOhos) && _playerCount <= 1) {
        if (Platform.isAndroid) {
          _disableAutoEnterPip();
        }
        if (PlatformUtils.isOhos ||
            !setSystemBrightness ||
            usedAppBrightnessFallback) {
          usedAppBrightnessFallback = false;
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      }

      return;
    }

    if (controlsLock.value) {
      onLockControl(false);
      return;
    }
    if (isDesktopPip) {
      exitDesktopPip();
      return;
    }
    if (isFullScreen.value) {
      triggerFullScreen(status: false);
      return;
    }
    Get.back();
  }
}
