import 'dart:io';

import 'package:PiliPlus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart'
    show deviceTouchSlop;
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/models/common/bar_hide_type.dart';
import 'package:PiliPlus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/models/common/follow_order_type.dart';
import 'package:PiliPlus/models/common/member/tab_type.dart';
import 'package:PiliPlus/models/common/mine_tab_type.dart';
import 'package:PiliPlus/models/common/msg/msg_unread_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/models/common/super_chat_type.dart';
import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/theme/theme_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/subtitle_pref_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/pages/setting/pages/fullscreen_sc.dart'
    show kFullScreenSCWidth;
import 'package:PiliPlus/plugin/pl_player/models/audio_output_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:PiliPlus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliPlus/plugin/pl_player/models/hwdec_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:crypto/crypto.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart' show FlexSchemeVariant;
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

abstract final class Pref {
  static final Box _setting = GStorage.setting;
  static Box get _video => GStorage.video;
  static final Box _localCache = GStorage.localCache;

  static bool _getBool(Box box, String key, bool defaultValue) {
    final v = box.get(key);
    return v is bool ? v : defaultValue;
  }

  static int _getInt(Box box, String key, int defaultValue) {
    final v = box.get(key);
    return v is int ? v : defaultValue;
  }

  static int? _getIntOrNull(Box box, String key) {
    final v = box.get(key);
    return v is int ? v : null;
  }

  static double _getDouble(Box box, String key, double defaultValue) {
    final v = box.get(key);
    return v is num ? v.toDouble() : defaultValue;
  }

  static String _getString(Box box, String key, String defaultValue) {
    final v = box.get(key);
    return v is String ? v : defaultValue;
  }

  static String? _getStringOrNull(Box box, String key) {
    final v = box.get(key);
    return v is String ? v : null;
  }

  static T _getEnum<T extends Enum>(
    Box box,
    String key,
    List<T> values,
    T defaultValue,
  ) {
    final v = box.get(key);
    return v is int && v >= 0 && v < values.length ? values[v] : defaultValue;
  }

  static List<double>? _getDoubleList(Box box, String key) {
    final v = box.get(key);
    if (v is! List) return null;
    final res = <double>[];
    for (final e in v) {
      if (e is num) {
        res.add(e.toDouble());
      } else {
        return null;
      }
    }
    return res;
  }

  static Set<int> _getIntSet(Box box, String key) {
    final v = box.get(key);
    if (v is Set<int>) return Set<int>.of(v);
    if (v is Iterable) {
      return <int>{
        for (final e in v)
          if (e is int) e,
      };
    }
    return <int>{};
  }

  static UserInfoData? get userInfoCache {
    final v = GStorage.userInfo.get('userInfoCache');
    return v is UserInfoData ? v : null;
  }

  static double get dynamicDetailRatioV2 =>
      _getDouble(_setting, SettingBoxKey.dynamicDetailRatioV2, 0.6);

  static Set<int> get blackMids =>
      _getIntSet(_localCache, LocalCacheKey.blackMids);

  static set blackMids(Set<int> blackMidsSet) =>
      _localCache.put(LocalCacheKey.blackMids, blackMidsSet);

  static RuleFilter get danmakuFilterRule {
    final v = _localCache.get(LocalCacheKey.danmakuFilterRules);
    return v is RuleFilter ? v : RuleFilter.empty();
  }

  static void setBlackMid(int mid) => _localCache.put(
    LocalCacheKey.blackMids,
    GlobalData().blackMids..add(mid),
  );

  static void removeBlackMid(int mid) => _localCache.put(
    LocalCacheKey.blackMids,
    GlobalData().blackMids..remove(mid),
  );

  static MemberTabType get memberTab => _getEnum(
    _setting,
    SettingBoxKey.memberTab,
    MemberTabType.values,
    MemberTabType.values[0],
  );

  static int get _themeTypeInt => _getEnum(
    _setting,
    SettingBoxKey.themeMode,
    ThemeType.values,
    ThemeType.system,
  ).index;

  static ThemeType get themeType => ThemeType.values[_themeTypeInt];

  static ThemeMode get themeMode => switch (_themeTypeInt) {
    0 => ThemeMode.light,
    1 => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static List<double> get springDescription {
    final list = _getDoubleList(_setting, SettingBoxKey.springDescription);
    if (list != null &&
        list.length >= 3 &&
        list.take(3).every((v) => v.isFinite && v > 0)) {
      return list;
    }
    // duration: 0.3, bounce: 0.0
    return const [1.0, 438.64908449286037, 41.88790204786391].toList();
  }
  //   [0.5, 100.0, 2.2 * math.sqrt(50)], // [mass, stiffness, damping]

  static List<double> get speedList {
    final list = _getDoubleList(_video, VideoBoxKey.speedsList);
    if (list != null && list.isNotEmpty) {
      return list;
    }
    return const [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 3.0].toList();
  }

  static List<Pair<SegmentType, SkipType>> get blockSettings {
    final list = _setting.get(SettingBoxKey.blockSettings);
    if (list is! List || list.length > SegmentType.values.length) {
      return SegmentType.values
          .map((i) => Pair(first: i, second: SkipType.skipOnce))
          .toList();
    }
    return SegmentType.values.map((item) {
      SkipType skipType = SkipType.skipOnce;
      if (item.index < list.length) {
        final v = list[item.index];
        if (v is int && v >= 0 && v < SkipType.values.length) {
          skipType = SkipType.values[v];
        }
      }
      return Pair<SegmentType, SkipType>(first: item, second: skipType);
    }).toList();
  }

  static List<Color> get blockColor {
    final list = _setting.get(SettingBoxKey.blockColor);
    if (list is! List || list.length != SegmentType.values.length) {
      return SegmentType.values.map((i) => i.color).toList();
    }
    return SegmentType.values.map((item) {
      final e = list[item.index];
      final color = e is String && e.isNotEmpty
          ? int.tryParse('FF$e', radix: 16)
          : null;
      return color != null ? Color(color) : item.color;
    }).toList();
  }

  static bool get feedBackEnable =>
      _getBool(_setting, SettingBoxKey.feedBackEnable, true);

  static int get picQuality =>
      _getInt(_setting, SettingBoxKey.defaultPicQa, 10);

  static DynamicBadgeMode get dynamicBadgeType => _getEnum(
    _setting,
    SettingBoxKey.dynamicBadgeMode,
    DynamicBadgeMode.values,
    DynamicBadgeMode.number,
  );

  static DynamicBadgeMode get msgBadgeMode => _getEnum(
    _setting,
    SettingBoxKey.msgBadgeMode,
    DynamicBadgeMode.values,
    DynamicBadgeMode.number,
  );

  static Set<MsgUnReadType> get msgUnReadTypeV2 {
    final raw = _setting.get(SettingBoxKey.msgUnReadTypeV2);
    if (raw is! List) return MsgUnReadType.values.toSet();
    return <MsgUnReadType>{
      for (final index in raw)
        if (index is int && index >= 0 && index < MsgUnReadType.values.length)
          MsgUnReadType.values[index],
    };
  }

  static NavigationBarType get defaultHomePage =>
      NavigationBarType.values[defaultHomePageIndex];

  static int get defaultHomePageIndex => _getEnum(
    _setting,
    SettingBoxKey.defaultHomePage,
    NavigationBarType.values,
    NavigationBarType.home,
  ).index;

  static int get previewQ =>
      _getInt(_setting, SettingBoxKey.previewQuality, 100);

  static double get smallCardWidth =>
      _getDouble(_setting, SettingBoxKey.smallCardWidth, 240.0);

  static double get recommendCardWidth =>
      _getDouble(_setting, SettingBoxKey.recommendCardWidth, 240.0);

  static UpPanelPosition get upPanelPosition => _getEnum(
    _setting,
    SettingBoxKey.upPanelPosition,
    UpPanelPosition.values,
    UpPanelPosition.leftFixed,
  );

  static FullScreenMode get fullScreenMode {
    final raw = _setting.get(SettingBoxKey.fullScreenMode);
    if (raw is int && raw >= 0 && raw < FullScreenMode.values.length) {
      return FullScreenMode.values[raw];
    }
    final FullScreenMode mode = horizontalScreen && DeviceUtils.isTablet
        ? .none
        : .auto;
    if (raw == null) {
      _setting.put(SettingBoxKey.fullScreenMode, mode.index);
    }
    return mode;
  }

  static BtmProgressBehavior get btmProgressBehavior => _getEnum(
    _setting,
    SettingBoxKey.btmProgressBehavior,
    BtmProgressBehavior.values,
    BtmProgressBehavior.alwaysShow,
  );

  static SubtitlePrefType get subtitlePreferenceV2 => _getEnum(
    _setting,
    SettingBoxKey.subtitlePreferenceV2,
    SubtitlePrefType.values,
    SubtitlePrefType.off,
  );

  static bool get useRelativeSlide =>
      _getBool(_setting, SettingBoxKey.useRelativeSlide, false);

  static int get sliderDuration =>
      _getInt(_setting, SettingBoxKey.sliderDuration, 90);

  static int get defaultVideoQa => _getInt(
    _setting,
    SettingBoxKey.defaultVideoQa,
    VideoQuality.super8k.code,
  );

  static int get defaultVideoQaCellular => _getInt(
    _setting,
    SettingBoxKey.defaultVideoQaCellular,
    VideoQuality.high1080.code,
  );

  static int get defaultAudioQa => _getInt(
    _setting,
    SettingBoxKey.defaultAudioQa,
    AudioQuality.hiRes.code,
  );

  static int get defaultAudioQaCellular => _getInt(
    _setting,
    SettingBoxKey.defaultAudioQaCellular,
    AudioQuality.k192.code,
  );

  static final Map<String, VideoDecodeFormatType> _videoDecodeFormatMap =
      VideoDecodeFormatType.values.asNameMap();

  static final Map<String, CDNService> _cdnServiceMap =
      CDNService.values.asNameMap();

  static List<VideoDecodeFormatType> get preferCodecs {
    final codecs = _setting.get(SettingBoxKey.preferCodecs);
    if (codecs is List) {
      if (codecs.isEmpty) return const <VideoDecodeFormatType>[];
      final parsed = <VideoDecodeFormatType>[
        for (final i in codecs)
          if (i is String) ?_videoDecodeFormatMap[i],
      ];
      if (parsed.isNotEmpty) {
        return parsed;
      }
    }
    return const <VideoDecodeFormatType>[.AVC, .AV1];
  }

  static List<VideoDecodeFormatType> get preferCodecsCellular {
    final codecs = _setting.get(SettingBoxKey.preferCodecsCellular);
    if (codecs is List) {
      if (codecs.isEmpty) return const <VideoDecodeFormatType>[];
      final parsed = <VideoDecodeFormatType>[
        for (final i in codecs)
          if (i is String) ?_videoDecodeFormatMap[i],
      ];
      if (parsed.isNotEmpty) {
        return parsed;
      }
    }
    return preferCodecs;
  }

  static String get hardwareDecoding => _getString(
    _setting,
    SettingBoxKey.hardwareDecoding,
    HwDecType.kHwdec,
  );

  static String get videoSync => _getString(
    _setting,
    SettingBoxKey.videoSync,
    Platform.isAndroid ? 'audio' : 'display-resample',
  );

  static String get autosync =>
      _getString(_setting, SettingBoxKey.autosync, '0');

  static CDNService get defaultCDNService {
    if (_setting.get(SettingBoxKey.CDNService) case final String cdnName) {
      return _cdnServiceMap[cdnName] ?? CDNService.backupUrl;
    }
    return CDNService.backupUrl;
  }

  static String get banWordForRecommend =>
      _getString(_setting, SettingBoxKey.banWordForRecommend, '');

  static String get banWordForReply =>
      _getString(_setting, SettingBoxKey.banWordForReply, '');

  static String get banWordForZone =>
      _getString(_setting, SettingBoxKey.banWordForZone, '');

  static bool get appRcmd => _getBool(_setting, SettingBoxKey.appRcmd, true);

  /// 首页推荐来源。新键优先，旧版本只存了 [appRcmd] 布尔值，按原语义映射。
  static RcmdSource get rcmdSource {
    final index = _getInt(_setting, SettingBoxKey.rcmdSource, -1);
    if (index >= 0 && index < RcmdSource.values.length) {
      return RcmdSource.values[index];
    }
    return appRcmd ? RcmdSource.app : RcmdSource.web;
  }

  static String get systemProxyHost =>
      _getString(_setting, SettingBoxKey.systemProxyHost, '');

  static String get systemProxyPort =>
      _getString(_setting, SettingBoxKey.systemProxyPort, '');

  static DynamicsTabType get defaultDynamicType =>
      DynamicsTabType.values[defaultDynamicTypeIndex];

  static int get defaultDynamicTypeIndex => _getEnum(
    _setting,
    SettingBoxKey.defaultDynamicType,
    DynamicsTabType.values,
    DynamicsTabType.all,
  ).index;

  static bool get showDynInteraction =>
      _getBool(_setting, SettingBoxKey.showDynInteraction, true);

  static double get blockLimit =>
      _getDouble(_setting, SettingBoxKey.blockLimit, 0.0);

  static double get refreshDisplacement => _getDouble(
    _setting,
    SettingBoxKey.refreshDisplacement,
    PlatformUtils.isMobile ? 20.0 : 40.0,
  );

  static String get blockUserID {
    String? blockUserID = _getStringOrNull(_setting, SettingBoxKey.blockUserID);
    if (blockUserID == null || blockUserID.isEmpty) {
      blockUserID = Digest(
        List.generate(16, (_) => Utils.random.nextInt(256)),
      ).toString();
      _setting.put(SettingBoxKey.blockUserID, blockUserID);
    }
    return blockUserID;
  }

  static bool get blockToast =>
      _getBool(_setting, SettingBoxKey.blockToast, true);

  static String get blockServer => _getString(
    _setting,
    SettingBoxKey.blockServer,
    SponsorBlockApi.server,
  );

  static bool get blockTrack =>
      _getBool(_setting, SettingBoxKey.blockTrack, !kDebugMode);

  static bool get checkDynamic =>
      _getBool(_setting, SettingBoxKey.checkDynamic, true);

  static int get dynamicPeriod =>
      _getInt(_setting, SettingBoxKey.dynamicPeriod, 5);

  static FlexSchemeVariant get schemeVariant => _getEnum(
    _setting,
    SettingBoxKey.schemeVariant,
    FlexSchemeVariant.values,
    FlexSchemeVariant.material3Legacy,
  );

  static double get danmakuFontScaleFS => _getDouble(
    _setting,
    SettingBoxKey.danmakuFontScaleFS,
    PlatformUtils.isMobile ? 1.2 : 1.7,
  );

  static bool get danmakuMassiveMode =>
      _getBool(_setting, SettingBoxKey.danmakuMassiveMode, false);

  static bool get danmakuFixedV =>
      _getBool(_setting, SettingBoxKey.danmakuFixedV, false);

  static bool get danmakuStatic2Scroll =>
      _getBool(_setting, SettingBoxKey.danmakuStatic2Scroll, false);

  static double get subtitleFontScale =>
      _getDouble(_setting, SettingBoxKey.subtitleFontScale, 1.0);

  static double get subtitleFontScaleFS =>
      _getDouble(_setting, SettingBoxKey.subtitleFontScaleFS, 1.5);

  static bool get showViewPoints =>
      _getBool(_setting, SettingBoxKey.showViewPoints, true);

  static bool get showRelatedVideo =>
      _getBool(_setting, SettingBoxKey.showRelatedVideo, true);

  static bool get showVideoReply =>
      _getBool(_setting, SettingBoxKey.showVideoReply, true);

  static bool get showBangumiReply =>
      _getBool(_setting, SettingBoxKey.showBangumiReply, true);

  static bool get alwaysExpandIntroPanel =>
      _getBool(_setting, SettingBoxKey.alwaysExpandIntroPanel, false);

  static bool get expandIntroPanelH =>
      _getBool(_setting, SettingBoxKey.expandIntroPanelH, false);

  static bool get horizontalSeasonPanel => _getBool(
    _setting,
    SettingBoxKey.horizontalSeasonPanel,
    horizontalScreen,
  );

  static bool get horizontalMemberPage => _getBool(
    _setting,
    SettingBoxKey.horizontalMemberPage,
    horizontalScreen,
  );

  static int? get replyLengthLimit {
    final int length = _getInt(_setting, SettingBoxKey.replyLengthLimit, 6);
    if (length <= 0) {
      return null;
    }
    return length;
  }

  static int get defaultPicQa =>
      _getInt(_setting, SettingBoxKey.defaultPicQa, 10);

  static double get danmakuLineHeight =>
      _getDouble(_setting, SettingBoxKey.danmakuLineHeight, 1.6);

  static bool get showArgueMsg =>
      _getBool(_setting, SettingBoxKey.showArgueMsg, false);

  static bool get reverseFromFirst =>
      _getBool(_setting, SettingBoxKey.reverseFromFirst, true);

  static int get subtitlePaddingH =>
      _getInt(_setting, SettingBoxKey.subtitlePaddingH, 24);

  static int get subtitlePaddingB =>
      _getInt(_setting, SettingBoxKey.subtitlePaddingB, 24);

  static double get subtitleBgOpacity =>
      _getDouble(_setting, SettingBoxKey.subtitleBgOpacity, 0.67);

  static double get subtitleStrokeWidth =>
      _getDouble(_setting, SettingBoxKey.subtitleStrokeWidth, 2.0);

  static int get subtitleFontWeight => _getInt(
    _setting,
    SettingBoxKey.subtitleFontWeight,
    5,
  ).clamp(0, FontWeight.values.length - 1);

  static bool get badCertificateCallback =>
      _getBool(_setting, SettingBoxKey.badCertificateCallback, false);

  static bool get continuePlayingPart =>
      _getBool(_setting, SettingBoxKey.continuePlayingPart, true);

  static bool get cdnSpeedTest =>
      _getBool(_setting, SettingBoxKey.cdnSpeedTest, true);

  static bool get autoUpdate =>
      _getBool(_setting, SettingBoxKey.autoUpdate, false);

  static bool get horizontalPreview =>
      _getBool(_setting, SettingBoxKey.horizontalPreview, false);

  static bool get openInBrowser =>
      _getBool(_setting, SettingBoxKey.openInBrowser, false);

  static bool get savedRcmdTip =>
      _getBool(_setting, SettingBoxKey.savedRcmdTip, true);

  static bool get showVipDanmaku =>
      _getBool(_setting, SettingBoxKey.showVipDanmaku, true);

  static bool get mergeDanmaku =>
      _getBool(_setting, SettingBoxKey.mergeDanmaku, true);

  static bool get showHotRcmd =>
      _getBool(_setting, SettingBoxKey.showHotRcmd, false);

  static String get audioNormalization =>
      _getString(_setting, SettingBoxKey.audioNormalization, '0');

  static String get fallbackNormalization =>
      _getString(_setting, SettingBoxKey.fallbackNormalization, '0');

  static SuperResolutionType get superResolutionType => _getEnum(
    _setting,
    SettingBoxKey.superResolutionType,
    SuperResolutionType.values,
    SuperResolutionType.disable,
  );

  static bool get preInitPlayer =>
      _getBool(_setting, SettingBoxKey.preInitPlayer, false);

  static bool get mainTabBarView =>
      _getBool(_setting, SettingBoxKey.mainTabBarView, true);

  static bool get searchSuggestion =>
      _getBool(_setting, SettingBoxKey.searchSuggestion, true);

  static bool get showDecorate =>
      _getBool(_setting, SettingBoxKey.showDecorate, true);

  static bool get showMedal =>
      _getBool(_setting, SettingBoxKey.showMedal, true);

  static bool get enableLivePhoto =>
      _getBool(_setting, SettingBoxKey.enableLivePhoto, true);

  static bool get showSeekPreview =>
      _getBool(_setting, SettingBoxKey.showSeekPreview, true);

  static bool get showDmChart =>
      _getBool(_setting, SettingBoxKey.showDmChart, true);

  static bool get enableCommAntifraud =>
      _getBool(_setting, SettingBoxKey.enableCommAntifraud, false);

  static bool get biliSendCommAntifraud =>
      Platform.isAndroid &&
      _getBool(_setting, SettingBoxKey.biliSendCommAntifraud, false);

  static bool get enableCreateDynAntifraud =>
      _getBool(_setting, SettingBoxKey.enableCreateDynAntifraud, false);

  static bool get coinWithLike =>
      _getBool(_setting, SettingBoxKey.coinWithLike, false);

  static bool get isPureBlackTheme =>
      _getBool(_setting, SettingBoxKey.isPureBlackTheme, false);

  static bool get antiGoodsDyn =>
      _getBool(_setting, SettingBoxKey.antiGoodsDyn, true);

  static bool get antiGoodsReply =>
      _getBool(_setting, SettingBoxKey.antiGoodsReply, true);

  static bool get expandDynLivePanel =>
      _getBool(_setting, SettingBoxKey.expandDynLivePanel, false);

  static bool get slideDismissReplyPage => _getBool(
    _setting,
    SettingBoxKey.slideDismissReplyPage,
    Platform.isIOS || PlatformUtils.isOhos,
  );

  static bool get showFSActionItem =>
      _getBool(_setting, SettingBoxKey.showFSActionItem, true);

  static bool get enableShrinkVideoSize =>
      _getBool(_setting, SettingBoxKey.enableShrinkVideoSize, true);

  static bool get showDynActionBar =>
      _getBool(_setting, SettingBoxKey.showDynActionBar, true);

  static bool get darkVideoPage =>
      _getBool(_setting, SettingBoxKey.darkVideoPage, false);

  static bool get enableSlideVolumeBrightness =>
      _getBool(_setting, SettingBoxKey.enableSlideVolumeBrightness, true);

  static bool get enableScrollVolume =>
      _getBool(_setting, SettingBoxKey.enableScrollVolume, true);

  static bool get enableSlideFS =>
      _getBool(_setting, SettingBoxKey.enableSlideFS, true);

  static int get retryCount => _getInt(_setting, SettingBoxKey.retryCount, 2);

  static int get retryDelay => _getInt(_setting, SettingBoxKey.retryDelay, 500);

  static int get liveQuality =>
      _getInt(_setting, SettingBoxKey.liveQuality, LiveQuality.origin.code);

  static int get liveQualityCellular => _getInt(
    _setting,
    SettingBoxKey.liveQualityCellular,
    LiveQuality.superHD.code,
  );

  static FontWeight get appFontWeight {
    final val = _getIntOrNull(_setting, SettingBoxKey.appFontWeightV2);
    if (val == null || val < 0 || val >= FontWeight.values.length) {
      return .normal;
    }
    return .values[val];
  }

  static bool get enableDragSubtitle =>
      _getBool(_setting, SettingBoxKey.enableDragSubtitle, false);

  static int get fastForBackwardDuration =>
      _getInt(_setting, SettingBoxKey.fastForBackwardDuration, 10);

  static bool get recordSearchHistory =>
      _getBool(_setting, SettingBoxKey.recordSearchHistory, true);

  static String get webdavUri =>
      _getString(_setting, SettingBoxKey.webdavUri, '');

  static String get webdavUsername =>
      _getString(_setting, SettingBoxKey.webdavUsername, '');

  static String get webdavPassword =>
      _getString(_setting, SettingBoxKey.webdavPassword, '');

  static String get webdavDirectory =>
      _getString(_setting, SettingBoxKey.webdavDirectory, '/');

  static bool get showPgcTimeline =>
      _getBool(_setting, SettingBoxKey.showPgcTimeline, true);

  static num get maxCacheSize {
    final v = _setting.get(SettingBoxKey.maxCacheSize);
    return v is num ? v : 1 << 30;
  }

  static bool get optTabletNav =>
      _getBool(_setting, SettingBoxKey.optTabletNav, true);

  static bool get horizontalScreen =>
      _getBool(_setting, SettingBoxKey.horizontalScreen, DeviceUtils.isTablet);

  static String get banWordForDyn =>
      _getString(_setting, SettingBoxKey.banWordForDyn, '');

  static bool get enableLog =>
      _getBool(_setting, SettingBoxKey.enableLog, true);

  static bool get disableAudioCDN =>
      _getBool(_setting, SettingBoxKey.disableAudioCDN, false);

  static int get minDurationForRcmd =>
      _getInt(_setting, SettingBoxKey.minDurationForRcmd, 0);

  static int get minPlayForRcmd =>
      _getInt(_setting, SettingBoxKey.minPlayForRcmd, 0);

  static int get minLikeRatioForRecommend =>
      _getInt(_setting, SettingBoxKey.minLikeRatioForRecommend, 0);

  static bool get exemptFilterForFollowed =>
      _getBool(_setting, SettingBoxKey.exemptFilterForFollowed, true);

  static bool get applyFilterToRelatedVideos =>
      _getBool(_setting, SettingBoxKey.applyFilterToRelatedVideos, true);

  static bool get enableBackgroundPlay =>
      _getBool(_setting, SettingBoxKey.enableBackgroundPlay, true);

  static bool get disableLikeMsg =>
      _getBool(_setting, SettingBoxKey.disableLikeMsg, false);

  static bool get enableWordRe =>
      _getBool(_setting, SettingBoxKey.enableWordRe, false);

  static bool get autoExitFullscreen =>
      _getBool(_setting, SettingBoxKey.enableAutoExit, true);

  static bool get autoPlayEnable =>
      _getBool(_setting, SettingBoxKey.autoPlayEnable, true);

  static bool get pipNoDanmaku =>
      _getBool(_setting, SettingBoxKey.pipNoDanmaku, false);

  static bool get enableVerticalExpand =>
      _getBool(_setting, SettingBoxKey.enableVerticalExpand, false);

  static double get defaultTextScale =>
      _getDouble(_setting, SettingBoxKey.defaultTextScale, 1.0);

  static double get uiScale =>
      _getDouble(_setting, SettingBoxKey.uiScale, 1.0);

  static bool get dynamicsWaterfallFlow => _getBool(
    _setting,
    SettingBoxKey.dynamicsWaterfallFlow,
    horizontalScreen,
  );

  static bool get hideTopBar =>
      _getBool(_setting, SettingBoxKey.hideTopBar, PlatformUtils.isMobile);

  static bool get hideBottomBar =>
      _getBool(_setting, SettingBoxKey.hideBottomBar, PlatformUtils.isMobile);

  static BarHideType get barHideType => _getEnum(
    _setting,
    SettingBoxKey.barHideType,
    BarHideType.values,
    BarHideType.sync,
  );

  static bool get enableSearchWord =>
      _getBool(_setting, SettingBoxKey.enableSearchWord, false);

  static bool get useSideBar =>
      _getBool(_setting, SettingBoxKey.useSideBar, false);

  static bool get hideSideBarLabel =>
      _getBool(_setting, SettingBoxKey.hideSideBarLabel, false);

  static bool get dynamicsShowAllFollowedUp =>
      _getBool(_setting, SettingBoxKey.dynamicsShowAllFollowedUp, false);

  static bool get enableShowDanmaku =>
      _getBool(_setting, SettingBoxKey.enableShowDanmaku, true);

  static bool get enableShowLiveDanmaku =>
      _getBool(_setting, SettingBoxKey.enableShowLiveDanmaku, true);

  static bool get enableQuickFav =>
      _getBool(_setting, SettingBoxKey.enableQuickFav, false);

  static bool get p1080 => _getBool(_setting, SettingBoxKey.p1080, true);

  static int get customColor =>
      _getInt(_setting, SettingBoxKey.customColor, 0);

  static bool get dynamicColor =>
      !Platform.isIOS &&
      !PlatformUtils.isOhos &&
      _getBool(_setting, SettingBoxKey.dynamicColor, true);

  static bool get enableSystemProxy =>
      _getBool(_setting, SettingBoxKey.enableSystemProxy, false);

  static bool get enableHttp2 =>
      _getBool(_setting, SettingBoxKey.enableHttp2, false);

  static ReplySortType get replySortType => _getEnum(
    _setting,
    SettingBoxKey.replySortType,
    ReplySortType.values,
    ReplySortType.hot,
  );

  static ReplySortType get reply2SortType => _getEnum(
    _setting,
    SettingBoxKey.reply2SortType,
    ReplySortType.values,
    ReplySortType.time,
  );

  static DynamicBadgeMode get dynamicBadgeMode => _getEnum(
    _setting,
    SettingBoxKey.dynamicBadgeMode,
    DynamicBadgeMode.values,
    DynamicBadgeMode.number,
  );

  static bool get enableMYBar =>
      _getBool(_setting, SettingBoxKey.enableMYBar, true);

  static Transition get pageTransition => _getEnum(
    _setting,
    SettingBoxKey.pageTransition,
    Transition.values,
    Transition.native,
  );

  static bool get enableQuickDouble =>
      _getBool(_setting, SettingBoxKey.enableQuickDouble, false);

  static bool get fullScreenGestureReverse =>
      _getBool(_setting, SettingBoxKey.fullScreenGestureReverse, false);

  static bool get autoPiP => _getBool(_setting, SettingBoxKey.autoPiP, true);

  static bool get enableSponsorBlock =>
      _getBool(_setting, SettingBoxKey.enableSponsorBlock, true);

  static bool get enableHA => _getBool(_setting, SettingBoxKey.enableHA, true);

  static Set<int> get danmakuBlockType =>
      _getIntSet(_setting, SettingBoxKey.danmakuBlockType);

  static int get danmakuWeight =>
      _getInt(_setting, SettingBoxKey.danmakuWeight, 0);

  static double get danmakuShowArea =>
      _getDouble(_setting, SettingBoxKey.danmakuShowArea, 0.5);

  static double get danmakuOpacity =>
      _getDouble(_setting, SettingBoxKey.danmakuOpacity, 1.0);

  static double get danmakuFontScale => _getDouble(
    _setting,
    SettingBoxKey.danmakuFontScale,
    PlatformUtils.isMobile ? 1.0 : 1.4,
  );

  static double get danmakuDuration =>
      _getDouble(_setting, SettingBoxKey.danmakuDuration, 7.0);

  static double get danmakuStaticDuration =>
      _getDouble(_setting, SettingBoxKey.danmakuStaticDuration, 4.0);

  static double get danmakuStrokeWidth => _getDouble(
    _setting,
    SettingBoxKey.danmakuStrokeWidth,
    PlatformUtils.isMobile ? 1.5 : 2.5,
  );

  static int get danmakuFontWeight => _getInt(
    _setting,
    SettingBoxKey.danmakuFontWeight,
    PlatformUtils.isMobile ? 5 : 6,
  );

  static bool get enableLongShowControl =>
      _getBool(_setting, SettingBoxKey.enableLongShowControl, false);

  static double get bufferSize {
    final defaultValue = Platform.isAndroid ? 16.0 : 4.0;
    final value = _getDouble(_setting, SettingBoxKey.bufferSize, defaultValue);
    return value.isFinite && value > 0 ? value : defaultValue;
  }

  static double get bufferSec {
    final value = _getDouble(_setting, SettingBoxKey.bufferSec, 16.0);
    return value.isFinite && value > 0 ? value : 16.0;
  }

  /// 直播流前向缓冲区大小（MB），0 表示跟随 [bufferSize] 的两倍
  static double get liveBufferSize =>
      _getDouble(_setting, SettingBoxKey.liveBufferSize, 0.0);

  /// 直播流缓冲时长上限（s），0 表示不限制
  static double get liveBufferSec =>
      _getDouble(_setting, SettingBoxKey.liveBufferSec, 0.0);

  static Map<String, String> initBuffer([double playbackSpeed = 1.0]) {
    final bufSec = Pref.bufferSec * playbackSpeed;
    final bufSiz = (Pref.bufferSize * 0x100000).toStringAsFixed(0);
    return {
      'cache': 'yes',
      'cache-secs': bufSec.toStringAsFixed(3),
      'demuxer-hysteresis-secs': (bufSec / 1.5).toStringAsFixed(3),
      'demuxer-max-bytes': bufSiz,
      'demuxer-max-back-bytes': bufSiz,
    };
  }

  static Map<String, String> initLiveBuffer() {
    final liveBufMb = liveBufferSize;
    final effectiveSizeMb = liveBufMb > 0 ? liveBufMb : bufferSize * 2;
    final buffer = {
      'cache': 'yes',
      'demuxer-max-bytes': (effectiveSizeMb * 0x100000).toStringAsFixed(0),
      'demuxer-max-back-bytes': '0',
    };
    final sec = Pref.liveBufferSec;
    if (sec > 0) {
      buffer['cache-secs'] = sec.toStringAsFixed(3);
      buffer['demuxer-hysteresis-secs'] = (sec / 1.5).toStringAsFixed(3);
    }
    return buffer;
  }

  static String get audioOutput => _getString(
    _setting,
    SettingBoxKey.audioOutput,
    AudioOutput.defaultValue,
  );

  static bool get enableAi => _getBool(_setting, SettingBoxKey.enableAi, true);

  static bool get enableOnlineTotal =>
      _getBool(_setting, SettingBoxKey.enableOnlineTotal, true);

  static bool get autoEnterFullScreen =>
      _getBool(_setting, SettingBoxKey.enableAutoEnter, false);

  static bool get enableAutoLongPressSpeed =>
      _getBool(_setting, SettingBoxKey.enableAutoLongPressSpeed, false);

  static double get playSpeedDefault =>
      _getDouble(_video, VideoBoxKey.playSpeedDefault, 1.0);

  static double get longPressSpeedDefault =>
      _getDouble(_video, VideoBoxKey.longPressSpeedDefault, 3.0);

  static bool get defaultShowComment =>
      _getBool(_setting, SettingBoxKey.defaultShowComment, false);

  static bool get enableTrending =>
      _getBool(_setting, SettingBoxKey.enableHotKey, true);

  static bool get enableSearchRcmd =>
      _getBool(_setting, SettingBoxKey.enableSearchRcmd, false);

  static bool get enableSaveLastData =>
      _getBool(_setting, SettingBoxKey.enableSaveLastData, true);

  static double get defaultToastOp =>
      _getDouble(_setting, SettingBoxKey.defaultToastOp, 1.0);

  static PlayRepeat get playRepeat => _getEnum(
    _video,
    VideoBoxKey.playRepeat,
    PlayRepeat.values,
    PlayRepeat.pause,
  );

  static int get cacheVideoFit => _getInt(
    _video,
    VideoBoxKey.cacheVideoFit,
    1,
  ).clamp(0, VideoFitType.values.length - 1);

  static bool get continuePlayInBackground =>
      _getBool(_setting, SettingBoxKey.continuePlayInBackground, true);

  static bool get directExitOnBack =>
      _getBool(_setting, SettingBoxKey.directExitOnBack, false);

  static bool get historyPause =>
      _getBool(_localCache, LocalCacheKey.historyPause, false);

  static int? get quickFavId => _getIntOrNull(_setting, SettingBoxKey.quickFavId);

  static bool get tempPlayerConf =>
      _getBool(_setting, SettingBoxKey.tempPlayerConf, false);

  static Color? get reduceLuxColor {
    final int? color = _getIntOrNull(_setting, SettingBoxKey.reduceLuxColor);
    if (color != null && color != 0xFFFFFFFF) {
      return Color(color);
    }
    return null;
  }

  static bool get showFsScreenshotBtn =>
      _getBool(_setting, SettingBoxKey.showFsScreenshotBtn, true);

  static bool get showFsLockBtn =>
      _getBool(_setting, SettingBoxKey.showFsLockBtn, true);

  static bool get silentDownImg =>
      _getBool(_setting, SettingBoxKey.silentDownImg, true);

  static String get buvid {
    String? value = _getStringOrNull(_setting, SettingBoxKey.buvid);
    if (value != null) return value;

    value = _getStringOrNull(_localCache, SettingBoxKey.buvid);
    if (value != null) {
      _setting.put(SettingBoxKey.buvid, value);
      _localCache.delete(SettingBoxKey.buvid);
    } else {
      value = LoginUtils.generateBuvid();
      GStorage.setting.put(SettingBoxKey.buvid, value);
    }

    return value;
  }

  static bool get showMemberShop =>
      _getBool(_setting, SettingBoxKey.showMemberShop, false);

  static SuperChatType get superChatType => _getEnum(
    _setting,
    SettingBoxKey.superChatType,
    SuperChatType.values,
    SuperChatType.valid,
  );

  static double get fullScreenSCWidth => _getDouble(
    _setting,
    SettingBoxKey.fullScreenSCWidth,
    kFullScreenSCWidth,
  );

  static bool get enableFullScreenSC =>
      _getBool(_setting, SettingBoxKey.enableFullScreenSC, true);

  static double get fullScreenSCOpacity =>
      _getDouble(_setting, SettingBoxKey.fullScreenSCOpacity, 1.0);

  static double get fullScreenSCScale =>
      _getDouble(_setting, SettingBoxKey.fullScreenSCScale, 1.0);

  static bool get minimizeOnExit =>
      _getBool(_setting, SettingBoxKey.minimizeOnExit, true);

  static Size get windowSize {
    final size = _getDoubleList(_setting, SettingBoxKey.windowSize);
    return size == null || size.length < 2
        ? const Size(1180.0, 720.0)
        : Size(size[0], size[1]);
  }

  static List<double>? get windowPosition {
    final pos = _getDoubleList(_setting, SettingBoxKey.windowPosition);
    return pos != null && pos.length >= 2 ? pos : null;
  }

  static bool get isWindowMaximized =>
      _getBool(_setting, SettingBoxKey.isWindowMaximized, false);

  static bool get keyboardControl =>
      _getBool(_setting, SettingBoxKey.keyboardControl, true);

  static bool get pauseOnMinimize =>
      _getBool(_setting, SettingBoxKey.pauseOnMinimize, false);

  static bool get showWindowTitleBar =>
      _getBool(_setting, SettingBoxKey.showWindowTitleBar, true);

  static double get desktopVolume =>
      _getDouble(_setting, SettingBoxKey.desktopVolume, 1.0);

  static SkipType get pgcSkipType => _getEnum(
    _setting,
    SettingBoxKey.pgcSkipType,
    SkipType.values,
    SkipType.skipOnce,
  );

  static PlayRepeat get audioPlayMode => _getEnum(
    _setting,
    SettingBoxKey.audioPlayMode,
    PlayRepeat.values,
    PlayRepeat.listOrder,
  );

  static bool get enablePlayAll =>
      _getBool(_setting, SettingBoxKey.enablePlayAll, true);

  static bool get enableTapDm =>
      _getBool(_setting, SettingBoxKey.enableTapDm, true);

  static bool get enableTwoFingerDoubleTapDm =>
      _getBool(_setting, SettingBoxKey.enableTwoFingerDoubleTapDm, true);

  static bool get showTrayIcon =>
      _getBool(_setting, SettingBoxKey.showTrayIcon, true);

  static bool get setSystemBrightness =>
      _getBool(_setting, SettingBoxKey.setSystemBrightness, false);

  static String? get downloadPath =>
      _getStringOrNull(_setting, SettingBoxKey.downloadPath);

  static String? get imageSavePath =>
      _getStringOrNull(_setting, SettingBoxKey.imageSavePath);

  static String? get liveCdnUrl =>
      _getStringOrNull(_setting, SettingBoxKey.liveCdnUrl);

  static bool get showBatteryLevel => _getBool(
    _setting,
    SettingBoxKey.showBatteryLevel,
    PlatformUtils.isMobile,
  );

  static FollowOrderType get followOrderType => _getEnum(
    _setting,
    SettingBoxKey.followOrderType,
    FollowOrderType.values,
    FollowOrderType.def,
  );

  static bool get enableImgMenu =>
      _getBool(_setting, SettingBoxKey.enableImgMenu, true);

  static bool get showDynDispute =>
      _getBool(_setting, SettingBoxKey.showDynDispute, false);

  static double get touchSlopH =>
      _getDouble(_setting, SettingBoxKey.touchSlopH, deviceTouchSlop + 6.0);

  static bool get saveReply =>
      _getBool(_setting, SettingBoxKey.saveReply, true);

  static bool get floatingNavBar =>
      _getBool(_setting, SettingBoxKey.floatingNavBar, false);

  static bool get removeSafeArea =>
      _getBool(_setting, SettingBoxKey.removeSafeArea, false);

  static int get angleDegrees =>
      _getInt(_setting, SettingBoxKey.angleDegrees, 30);

  static double get playerVolume => // mobile
      _getDouble(_setting, SettingBoxKey.playerVolume, 100.0);

  static double get maxVolume => // desktop
      _getDouble(_setting, SettingBoxKey.maxVolume, 2.0);

  static List? get liveStream {
    final v = _setting.get(SettingBoxKey.liveStream);
    return v is List ? v : null;
  }

  static bool get enableDocProvider =>
      _getBool(_setting, SettingBoxKey.enableDocProvider, false);

  static bool get enableEmoteTooltip =>
      _getBool(_setting, SettingBoxKey.enableEmoteTooltip, false);

  static Set<MineTabType> get mineTabs {
    final raw = _setting.get(SettingBoxKey.mineTabs);
    if (raw is! List) return MineTabType.kDefault;
    return <MineTabType>{
      for (final index in raw)
        if (index is int && index >= 0 && index < MineTabType.values.length)
          MineTabType.values[index],
    };
  }

  static bool get blockAtOnlyReply =>
      _getBool(_setting, SettingBoxKey.blockAtOnlyReply, false);

  static int? get blockReplyAtCount =>
      _getIntOrNull(_setting, SettingBoxKey.blockReplyAtCount);

  static bool get filterIntro =>
      _getBool(_setting, SettingBoxKey.filterIntro, false);

  static int get foldDepth => _getInt(_setting, SettingBoxKey.foldDepth, 0);

  static bool get showRefreshFAB =>
      _getBool(_setting, SettingBoxKey.showRefreshFAB, true);

  static bool get cachePlayInfo =>
      _getBool(_setting, SettingBoxKey.cachePlayInfo, true);

  static bool get autoWearMedal =>
      _getBool(_setting, SettingBoxKey.autoWearMedal, false);

  static bool get showImageViewProgress =>
      _getBool(_setting, SettingBoxKey.showImageViewProgress, true);
}
