import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/reply/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Strict isolation adapter bridging HarmonyOS video detail widgets to
/// PiliPlus's upstream [VideoDetailController], [VideoReplyController],
/// intro controllers, and [PlPlayerController].
///
/// Ownership contract:
/// - `VideoDetailPageV` exclusively creates (`Get.put(..., tag: heroTag)`) and
///   disposes all video controllers and the `PlPlayerController` lifecycle.
/// - This adapter ONLY performs safe, lazy lookups via [Get.isRegistered] and
///   [Get.find] using [heroTag], so it never races with `VideoDetailPageV`'s
///   `initState` or leaks orphaned controllers on disposal.
class HarmonyVideoAdapter {
  HarmonyVideoAdapter({String? heroTag})
    : heroTag = heroTag ?? resolveHeroTagFromArguments();

  /// Unique GetX instance tag (`Get.arguments['heroTag']`) shared across
  /// [VideoDetailController], [VideoReplyController], and intro controllers.
  final String? heroTag;

  /// Safely extracts `heroTag` from route arguments (defaults to [Get.arguments]).
  static String? resolveHeroTagFromArguments([Object? arguments]) {
    final source = arguments ?? Get.arguments;
    if (source is Map) {
      final raw = source['heroTag'];
      if (raw is String && raw.isNotEmpty) {
        return raw;
      }
      if (raw != null) {
        final text = raw.toString();
        if (text.isNotEmpty) {
          return text;
        }
      }
    }
    return null;
  }

  /// Upstream [VideoDetailController] registered under [heroTag], if mounted.
  VideoDetailController? get controller => _findOrNull<VideoDetailController>();

  /// Upstream [VideoReplyController] registered under [heroTag], if mounted.
  VideoReplyController? get replyController =>
      _findOrNull<VideoReplyController>();

  /// Upstream [UgcIntroController] registered under [heroTag], if mounted.
  UgcIntroController? get ugcIntroController =>
      _findOrNull<UgcIntroController>();

  /// Upstream [PgcIntroController] registered under [heroTag], if mounted.
  PgcIntroController? get pgcIntroController =>
      _findOrNull<PgcIntroController>();

  /// Upstream [LocalIntroController] registered under [heroTag], if mounted.
  LocalIntroController? get localIntroController =>
      _findOrNull<LocalIntroController>();

  /// Upstream [PlPlayerController] owned by [VideoDetailController].
  PlPlayerController? get playerController => controller?.plPlayerController;

  /// True once `VideoDetailPageV` has registered [VideoDetailController].
  bool get isAttached => controller != null;

  // ---------------------------------------------------------------------------
  // Video metadata & mode flags (verified against lib/pages/video/controller.dart)
  // ---------------------------------------------------------------------------

  String? get bvid => controller?.bvid;

  int? get aid => controller?.aid;

  RxInt? get cidRx => controller?.cid;

  RxString? get coverRx => controller?.cover;

  VideoType? get videoType => controller?.videoType;

  bool get isUgc => controller?.isUgc ?? true;

  bool get isFileSource => controller?.isFileSource ?? false;

  bool get showReply => controller?.showReply ?? true;

  bool get showRelatedVideo => controller?.showRelatedVideo ?? true;

  bool get autoPlay => controller?.autoPlay ?? false;

  bool get isPortrait => controller?.isPortrait ?? true;

  bool get isFullScreen => playerController?.isFullScreen.value ?? false;

  RxBool? get isFullScreenRx => playerController?.isFullScreen;

  RxBool? get isVerticalRx => controller?.isVertical;

  RxBool? get videoStateRx => controller?.videoState;

  RxDouble? get scrollRatioRx => controller?.scrollRatio;

  bool get darkVideoPage =>
      playerController?.darkVideoPage ?? Pref.darkVideoPage;

  bool get removeSafeArea => controller?.removeSafeArea ?? false;

  /// Mirrors `biliharmony`'s incognito/history-paused indicator using PiliPlus's
  /// persisted `Pref.historyPause` setting.
  bool get isHistoryPaused => Pref.historyPause;

  /// Best-effort title lookup across UGC and PGC intro controllers.
  String get videoTitle {
    try {
      if (isUgc) {
        return ugcIntroController?.videoDetail.value.title ?? '';
      }
      return pgcIntroController?.pgcItem.title ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Best-effort uploader name lookup across UGC and PGC intro controllers.
  String get upName {
    try {
      if (isUgc) {
        return ugcIntroController?.videoDetail.value.owner?.name ?? '';
      }
      return pgcIntroController?.pgcItem.upInfo?.uname ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Best-effort cover URL lookup from [VideoDetailController.cover].
  String get coverUrl => coverRx?.value ?? '';

  /// Matches `VideoDetailPageV._shouldShowSeasonPanel`.
  bool shouldShowSeasonPanel({required bool isPortraitLayout}) {
    final ctr = controller;
    if (ctr == null ||
        ctr.isFileSource ||
        isPortraitLayout ||
        !ctr.plPlayerController.horizontalSeasonPanel) {
      return false;
    }
    try {
      if (ctr.isUgc) {
        return ugcIntroController?.videoDetail.value.hasSeasonOrParts ?? false;
      }
      return pgcIntroController?.pgcItem.hasEpisodesOrSeasons ?? false;
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // TabController & reply count (verified against lib/pages/video/view.dart)
  // ---------------------------------------------------------------------------

  /// Upstream [TabController] owned by [VideoDetailController.tabCtr].
  TabController? get tabController => controller?.tabCtr;

  /// Reactive reply count (`-1` while loading) from [VideoReplyController.count].
  RxInt? get replyCountRx => replyController?.count;

  /// Current reply count (`-1` while loading or unavailable).
  int get replyCount => replyController?.count.value ?? -1;

  /// Compact localized count string (`''` while unloaded, otherwise `NumUtils.numFormat`).
  String get formattedReplyCount {
    final count = replyCount;
    return count < 0 ? '' : NumUtils.numFormat(count);
  }

  /// Builds the exact tab label sequence used by `VideoDetailPageV.buildTabBar`.
  List<String> resolveTabLabels({
    String? introText,
    bool showIntro = true,
    bool shouldShowSeasonPanel = false,
  }) {
    return <String>[
      if (showIntro) isFileSource ? '离线视频' : (introText ?? '简介'),
      if (showReply) '评论',
      if (shouldShowSeasonPanel) '播放列表',
    ];
  }

  /// Selects [index] on [VideoDetailController.tabCtr], or smoothly scrolls the
  /// active tab to the top when re-tapped (matching `VideoDetailPageV.buildTabBar`).
  void selectTab(
    int index, {
    String? tabLabel,
    bool preferNestedAnimToTop = false,
  }) {
    final tabCtr = tabController;
    if (tabCtr == null || index < 0 || index >= tabCtr.length) {
      return;
    }
    if (tabCtr.index == index && !tabCtr.indexIsChanging) {
      scrollCurrentTabToTop(
        tabLabel: tabLabel ?? (index == 0 ? '简介' : '评论'),
        preferNestedAnimToTop: preferNestedAnimToTop,
      );
      return;
    }
    tabCtr.animateTo(index);
  }

  /// Scrolls the active video detail scroll view back to the top, mirroring
  /// `VideoDetailPageV.buildTabBar`'s `animToTop` dispatch.
  void scrollCurrentTabToTop({
    required String tabLabel,
    bool preferNestedAnimToTop = false,
  }) {
    final ctr = controller;
    if (ctr == null) {
      return;
    }
    if (preferNestedAnimToTop) {
      ctr.animToTop();
      return;
    }
    if (ctr.isFileSource || tabLabel == '简介' || tabLabel == '相关视频') {
      ctr.introScrollCtr?.animToTop();
    } else if (tabLabel.startsWith('评论')) {
      replyController?.animateToTop();
    }
  }

  // ---------------------------------------------------------------------------
  // Danmaku toggle & composer (verified against controller.dart & view.dart)
  // ---------------------------------------------------------------------------

  /// Reactive danmaku visibility toggle from [PlPlayerController.enableShowDanmaku].
  RxBool? get enableShowDanmakuRx => playerController?.enableShowDanmaku;

  /// Current danmaku visibility state.
  bool get isDanmakuEnabled =>
      playerController?.enableShowDanmaku.value ?? Pref.enableShowDanmaku;

  /// True if the uploader disabled danmaku for the current `cid`.
  bool get isDanmakuClosedByUploader {
    final ctr = controller;
    if (ctr == null) {
      return false;
    }
    return ctr.plPlayerController.dmState.contains(ctr.cid.value);
  }

  /// Toggles danmaku display and persists `SettingBoxKey.enableShowDanmaku`
  /// unless temporary player config (`tempPlayerConf`) is active.
  bool toggleDanmaku() {
    final ctr = playerController;
    if (ctr == null) {
      return Pref.enableShowDanmaku;
    }
    final nextValue = !ctr.enableShowDanmaku.value;
    ctr.enableShowDanmaku.value = nextValue;
    if (!ctr.tempPlayerConf) {
      GStorage.setting.put(SettingBoxKey.enableShowDanmaku, nextValue);
    }
    return nextValue;
  }

  /// Opens PiliPlus's native danmaku composer sheet (handling pause/resume and
  /// immediate local danmaku insertion via `VideoDetailController.showShootDanmakuSheet`).
  Future<void> openSendDanmakuSheet() async {
    final ctr = controller;
    if (ctr == null) {
      return;
    }
    await ctr.showShootDanmakuSheet();
  }

  T? _findOrNull<T extends Object>() {
    final tag = heroTag;
    if (tag == null || tag.isEmpty) {
      return null;
    }
    if (!Get.isRegistered<T>(tag: tag)) {
      return null;
    }
    return Get.find<T>(tag: tag);
  }
}
