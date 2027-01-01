import 'dart:async';
import 'dart:convert' show utf8, jsonDecode;
import 'dart:io' show Platform, File;

import 'package:PiliPlus/bili_stream/bili_stream_engine.dart';
import 'package:PiliPlus/bili_stream/ohos_codec_capability.dart';
import 'package:PiliPlus/bili_stream/player_unite_grpc.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/modal_bottom_sheet_layout.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/action_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/media_list/media_list.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/models_new/video/video_pbp/data.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/data.dart';
import 'package:PiliPlus/pages/audio/view.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/pages/video/download_panel/view.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/medialist/view.dart';
import 'package:PiliPlus/pages/video/note/view.dart';
import 'package:PiliPlus/pages/video/post_panel/view.dart';
import 'package:PiliPlus/pages/video/related/controller.dart';
import 'package:PiliPlus/pages/video/send_danmaku/view.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/heart_beat_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/connectivity_utils.dart';
import 'package:PiliPlus/utils/extension/nested_scroll_ext.dart';
import 'package:PiliPlus/utils/ohos/preload_helper.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/reply_scheme_helper.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/subtitle_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart' show Options;
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart'
    show ExtendedNestedScrollViewState, NestedScrollPosition;
import 'package:flutter/foundation.dart' show kDebugMode, compute;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
// ignore: undefined_hidden_name
import 'package:media_kit/media_kit.dart' hide Subtitle;

typedef SubtitleData = ({bool isData, String id});

String _decodeJsonSubtitleToVtt(String raw) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw.startsWith('\uFEFF') ? raw.substring(1) : raw);
  } catch (_) {
    return 'WEBVTT\n\n';
  }
  if (decoded is! Map) {
    return 'WEBVTT\n\n';
  }
  final body = decoded['body'];
  if (body is! List) {
    return 'WEBVTT\n\n';
  }
  return SubtitleUtils.json2Vtt(body);
}

class VideoDetailController extends GetxController
    with GetTickerProviderStateMixin, BlockMixin {
  /// 路由传参
  late final Map args;
  late String bvid;
  late int aid;
  late final RxInt cid;
  int? epId;
  int? seasonId;
  int? pgcType;
  late final String heroTag;
  late final RxString cover;

  // 视频类型 默认投稿视频
  late final VideoType videoType;
  @override
  late final isUgc = videoType == VideoType.ugc;
  VideoType? _actualVideoType;
  late final localIntroCtr = Get.find<LocalIntroController>(tag: heroTag);
  late final ugcIntroCtr = Get.find<UgcIntroController>(tag: heroTag);
  late final pgcIntroCtr = Get.find<PgcIntroController>(tag: heroTag);

  // 页面来源 稍后再看 收藏夹
  late bool isPlayAll;
  late SourceType sourceType;
  late BiliDownloadEntryInfo entry;
  @override
  late bool isFileSource;
  late bool _mediaDesc = false;
  late final RxList<MediaListItemModel> mediaList = <MediaListItemModel>[].obs;
  late String watchLaterTitle;

  /// tabs相关配置
  late TabController tabCtr;
  final List<TabController> _pendingDisposeTabControllers = [];

  TabController replaceTabController(int length, {int? initialIndex}) {
    final oldCtr = tabCtr;
    final resolvedIndex = length == 0
        ? 0
        : (initialIndex ?? oldCtr.index).clamp(0, length - 1);
    tabCtr = TabController(
      vsync: this,
      length: length,
      initialIndex: resolvedIndex,
    );
    _pendingDisposeTabControllers.add(oldCtr);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pendingDisposeTabControllers.remove(oldCtr)) {
        oldCtr.dispose();
      }
    });
    return tabCtr;
  }

  // 请求返回的视频信息
  late PlayUrlModel data;
  bool _hasData = false;
  bool get hasData => _hasData;
  final RxBool videoState = false.obs;

  /// 播放器配置 画质 音质 解码格式
  final Rxn<VideoQuality> currentVideoQa = Rxn<VideoQuality>();
  AudioQuality? currentAudioQa;
  late VideoDecodeFormatType currentDecodeFormats;

  // 是否开始自动播放 存在多p的情况下，第二p需要为true
  final RxBool _autoPlay = Pref.autoPlayEnable.obs;

  final videoPlayerKey = GlobalKey();
  final childKey = GlobalKey<MiniScaffoldState>();

  final plPlayerController = PlPlayerController.getInstance()
    ..brightness.value = -1;
  bool get setSystemBrightness => plPlayerController.setSystemBrightness;
  bool get removeSafeArea => plPlayerController.removeSafeArea;
  double get uiScale => plPlayerController.uiScale;

  late VideoItem firstVideo;
  String? videoUrl;
  String? audioUrl;
  Duration? defaultST;
  Duration? _playedTime;
  Duration? get playedTime => _playedTime;
  set playedTime(Duration? value) {
    _playedTime = value;
    if (PlatformUtils.isOhos && value != null) {
      final totalMs = plPlayerController.durationInMilliseconds;
      if (totalMs > 0) {
        maybePreloadNextEpisode(value, Duration(milliseconds: totalMs));
      }
    }
  }

  int? _ohosPreloadedForCid;

  String playedTimePos(bool hasParams) {
    final pos = playedTime?.inMilliseconds;
    if (pos != null && pos > 0) {
      return '${hasParams ? '&' : '?'}t=${pos / 1000}';
    }
    return '';
  }

  // 亮度
  double? brightness;

  int? _rotate = PlatformUtils.isDesktop ? 0 : null;
  int calcRotate(int value) => (_rotate! + value) % 360;
  set rotate(int value) {
    if (_rotate == value) return;
    final player = plPlayerController.videoPlayerController;
    if (player == null) return;
    _rotate = value;
    player.setProperty('video-rotate', _rotate.toString());
  }

  VoidCallback? onShowSettingSheet;
  AnimationController? _toolbarAnimCtr;
  AnimationController get toolbarAnimCtr =>
      _toolbarAnimCtr ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 180),
      );

  Box setting = GStorage.setting;

  // 预设的解码格式
  late List<VideoDecodeFormatType> preferCodecs = Pref.preferCodecs;

  bool get showReply => isFileSource
      ? false
      : isUgc
      ? plPlayerController.showVideoReply
      : plPlayerController.showBangumiReply;

  bool get showRelatedVideo =>
      isFileSource ? false : plPlayerController.showRelatedVideo;

  ScrollController? introScrollCtr;
  ScrollController get effectiveIntroScrollCtr =>
      introScrollCtr ??= ScrollController();

  PlayerStatus? playerStatus;

  late final nestedKey = GlobalKey<ExtendedNestedScrollViewState>();
  ScrollController? _nestedScrollController;
  ScrollController get nestedScrollController =>
      _nestedScrollController ??= ScrollController();

  late double ratio;
  late bool verticalLayout;
  late final RxBool isVertical;
  late final RxDouble scrollRatio = 0.0.obs;

  late double videoHeight;
  late double minVideoHeight;
  late double maxVideoHeight;
  late double lastPinnedHeight = maxVideoHeight;

  void onSetVideoConstraints(
    double videoHeight,
    double minVideoHeight,
    double maxVideoHeight,
  ) {
    this.videoHeight = videoHeight;
    this.minVideoHeight = minVideoHeight;
    this.maxVideoHeight = maxVideoHeight;
  }

  void _refreshPage() {
    final positions = _nestedScrollController?.positions;
    if (positions == null || positions.isEmpty) return;
    (positions.single as NestedScrollPosition).localJumpTo(0);
    nestedKey.currentState?.refresh();
  }

  void animToTop([_]) {
    nestedKey.currentState?.animToTop();
  }

  bool _needRefreshOnDimensionChanged(bool isVertical) {
    if (isFullScreen) {
      if (PlatformUtils.isMobile) {
        plPlayerController.changeOrientation(isVertical: isVertical);
      }
      return false;
    }
    return true;
  }

  @pragma('vm:notify-debugger-on-exception')
  void _setVideoHeight() {
    try {
      var width = firstVideo.width;
      var height = firstVideo.height;
      if (width == null || height == null) {
        if (isUgc && !isFileSource) {
          final cid = this.cid.value;
          final part = ugcIntroCtr.videoDetail.value.pages?.firstWhereOrNull(
            (e) => e.cid == cid,
          );
          if (part != null && part.dimension != null) {
            final dimension = part.dimension!;
            width = dimension.width;
            height = dimension.height;
          } else {
            return;
          }
        } else {
          return;
        }
      }

      final layoutInfo = Dimension.calcLayoutInfo(width, height);
      final newRatio = layoutInfo.ratio;
      final newIsVertical = layoutInfo.isVertical;
      verticalLayout = layoutInfo.verticalLayout;
      final needsRefresh = ratio != newRatio;
      ratio = newRatio;

      if (_nestedScrollController?.hasClients != true) {
        if (isVertical.rawValue != newIsVertical) {
          isVertical.value = newIsVertical;
          _needRefreshOnDimensionChanged(newIsVertical);
        }
        return;
      }
      if (isVertical.rawValue != newIsVertical) {
        isVertical.value = newIsVertical;
        if (_needRefreshOnDimensionChanged(newIsVertical) || needsRefresh) {
          _refreshPage();
        }
      } else if (needsRefresh) {
        _refreshPage();
      }
    } catch (_) {}
  }

  final isLoginVideo = Accounts.get(AccountType.video).isLogin;

  late final watchProgress = GStorage.watchProgress;
  void cacheLocalProgress() {
    if (!isFileSource) return;
    if (plPlayerController.playerStatus.isCompleted) {
      watchProgress.put(cid.value.toString(), entry.totalTimeMilli);
    } else if (playedTime case final playedTime?) {
      watchProgress.put(cid.value.toString(), playedTime.inMilliseconds);
    }
  }

  void _initLocalSkipIfNeeded() {
    if (plPlayerController.enableBlock) {
      resetBlock();
      if (entry.segments case final list? when list.isNotEmpty) {
        handleSBData(list);
      }
    }
  }

  void initFileSource(BiliDownloadEntryInfo entry) {
    this.entry = entry;
    // block
    _initLocalSkipIfNeeded();
    // viewPoint
    if (plPlayerController.showViewPoints) {
      final viewPoints = entry.viewPoints;
      if (viewPoints != null && viewPoints.isNotEmpty) {
        try {
          final duration = (entry.totalTimeMilli / 1000);
          viewPointList.value = viewPoints
              .map((e) => e.toSegment(duration))
              .toList();
        } catch (_) {
          if (kDebugMode) rethrow;
        }
      }
    }
    // subtitle
    final subtitles = entry.subtitles;
    if (subtitles != null && subtitles.isNotEmpty) {
      this.subtitles.assignAll(subtitles);
      final pref = Pref.subtitlePreferenceV2;
      final firstIsAi = subtitles.first.lan.startsWith('ai');
      final idx = switch (pref) {
        .off => 0,
        .on => 1,
        .withoutAi => firstIsAi ? 0 : 1,
        .auto => !firstIsAi ? 1 : 0,
      };
      _desiredSubtitleIndex = idx;
      vttSubtitlesIndex.value = idx;
      if (pref == .auto && firstIsAi && PlatformUtils.isMobile) {
        unawaited(_enableAutoSubtitleIfMuted(cid.value));
      }
    } else {
      _desiredSubtitleIndex = 0;
    }
    // volume
    volume = entry.volume;
    firstVideo = VideoItem(
      id: entry.preferedVideoQuality,
      quality: VideoQuality.fromCode(entry.preferedVideoQuality),
      width: entry.ep?.width ?? entry.pageData?.width ?? 1,
      height: entry.ep?.height ?? entry.pageData?.height ?? 1,
    );
    if (watchProgress.get(cid.value.toString()) case final int progress?) {
      if (progress >= entry.totalTimeMilli - 400) {
        defaultST = Duration.zero;
      } else {
        defaultST = Duration(milliseconds: progress);
      }
    } else {
      defaultST = Duration.zero;
    }
    data = PlayUrlModel(timeLength: entry.totalTimeMilli);
    _hasData = true;
    _setVideoHeight();
  }

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments is Map ? Get.arguments as Map : {};
    this.args = args;
    videoType = args['videoType'] is VideoType
        ? args['videoType'] as VideoType
        : VideoType.ugc;
    if (videoType == VideoType.pgc) {
      if (!isLoginVideo) {
        _actualVideoType = VideoType.ugc;
      }
    }

    bvid = args['bvid'] is String ? args['bvid'] as String : '';
    aid = args['aid'] is int ? args['aid'] as int : 0;
    cid = RxInt(args['cid'] is int ? args['cid'] as int : 0);
    epId = args['epId'] is int ? args['epId'] as int : null;
    seasonId = args['seasonId'] is int ? args['seasonId'] as int : null;
    pgcType = args['pgcType'] is int ? args['pgcType'] as int : null;
    heroTag = args['heroTag'] is String ? args['heroTag'] as String : '';
    cover = RxString(args['cover'] is String ? args['cover'] as String : '');

    final Dimension? dimension = args['dimension'] is Dimension
        ? args['dimension'] as Dimension
        : null;
    final layoutInfo = dimension?.layoutInfo ?? Dimension.kVideoLayoutInfo;
    ratio = layoutInfo.ratio;
    isVertical = RxBool(layoutInfo.isVertical);
    verticalLayout = layoutInfo.verticalLayout;

    sourceType = args['sourceType'] is SourceType
        ? args['sourceType'] as SourceType
        : SourceType.normal;
    final rawEntry = args['entry'];
    isFileSource =
        sourceType == SourceType.file && rawEntry is BiliDownloadEntryInfo;
    isPlayAll = sourceType != SourceType.normal && !isFileSource;
    if (isFileSource) {
      initFileSource(rawEntry as BiliDownloadEntryInfo);
    } else if (isPlayAll) {
      watchLaterTitle = args['favTitle'] is String
          ? args['favTitle'] as String
          : '';
      _mediaDesc = args['desc'] is bool ? args['desc'] as bool : false;
      getMediaList();
    }

    tabCtr = TabController(
      length: 2,
      vsync: this,
      initialIndex: Pref.defaultShowComment || args.containsKey(rootRpIdKey)
          ? 1
          : 0,
    );
  }

  bool _isLoadingMediaList = false;
  int _mediaListGen = 0;

  Future<void> getMediaList({
    bool isReverse = false,
    bool isLoadPrevious = false,
  }) async {
    final count = args['count'];
    if (!isReverse &&
        (_isLoadingMediaList || (count != null && mediaList.length >= count))) {
      return;
    }
    if (isReverse) {
      _mediaListGen++;
    }
    final gen = _mediaListGen;
    _isLoadingMediaList = true;
    try {
      final res = await UserHttp.getMediaList(
        type: args['mediaType'] ?? sourceType.mediaType,
        bizId: args['mediaId'] ?? -1,
        ps: 20,
        direction: isLoadPrevious ? true : false,
        oid: isReverse
            ? null
            : mediaList.isEmpty
            ? args['isContinuePlaying'] == true
                  ? args['oid']
                  : null
            : isLoadPrevious
            ? mediaList.first.aid
            : mediaList.last.aid,
        otype: isReverse
            ? null
            : mediaList.isEmpty
            ? null
            : isLoadPrevious
            ? mediaList.first.type
            : mediaList.last.type,
        desc: _mediaDesc,
        sortField: args['sortField'] ?? 1,
        withCurrent: mediaList.isEmpty && args['isContinuePlaying'] == true
            ? true
            : false,
      );
      if (isClosed || gen != _mediaListGen) return;
      if (res case Success(:final response)) {
        if (response.mediaList.isNotEmpty) {
          if (isReverse) {
            mediaList.value = response.mediaList;
            for (final item in mediaList) {
              if (item.cid != null) {
                try {
                  ugcIntroCtr.onChangeEpisode(item);
                } catch (_) {}
                break;
              }
            }
          } else if (isLoadPrevious) {
            mediaList.insertAll(0, response.mediaList);
          } else {
            mediaList.addAll(response.mediaList);
          }
        }
      } else {
        res.toast();
      }
    } finally {
      if (gen == _mediaListGen) {
        _isLoadingMediaList = false;
      }
    }
  }

  void showMediaListPanel(BuildContext context) {
    if (mediaList.isNotEmpty) {
      Widget panel() => MediaListPanel(
        mediaList: mediaList,
        onChangeEpisode: (episode) {
          try {
            ugcIntroCtr.onChangeEpisode(episode);
          } catch (_) {}
        },
        panelTitle: watchLaterTitle,
        bvid: bvid,
        count: args['count'],
        loadMoreMedia: getMediaList,
        desc: _mediaDesc,
        onReverse: () {
          _mediaDesc = !_mediaDesc;
          getMediaList(isReverse: true);
        },
        loadPrevious: args['isContinuePlaying'] == true
            ? () => getMediaList(isLoadPrevious: true)
            : null,
        onDelete:
            sourceType == SourceType.watchLater ||
                (sourceType == SourceType.fav && args['isOwner'] == true)
            ? (item, index) async {
                if (sourceType == SourceType.watchLater) {
                  final res = await UserHttp.toViewDel(aids: item.aid!);
                  if (isClosed) return;
                  if (res.isSuccess) {
                    mediaList.remove(item);
                  }
                } else {
                  final res = await FavHttp.favVideo(
                    resources: '${item.aid}:${item.type}',
                    delIds: '${args['mediaId']}',
                  );
                  if (isClosed) return;
                  if (res.isSuccess) {
                    mediaList.remove(item);
                    SmartDialog.showToast('取消收藏');
                  } else {
                    res.toast();
                  }
                }
              }
            : null,
      );
      if (plPlayerController.isFullScreen.value || showVideoSheet) {
        PageUtils.showVideoBottomSheet(
          context,
          child: plPlayerController.darkVideoPage
              ? Theme(data: ThemeUtils.darkTheme, child: panel())
              : panel(),
        );
      } else {
        childKey.currentState?.showBottomSheet(
          constraints: const BoxConstraints(),
          (context) => panel(),
        );
      }
    } else {
      getMediaList();
    }
  }

  bool isPortrait = true;

  bool get horizontalScreen => plPlayerController.horizontalScreen;

  bool get showVideoSheet =>
      (!horizontalScreen && !isPortrait) || plPlayerController.isDesktopPip;

  @override
  late final RxString videoLabel = ''.obs;
  @override
  int? get timeLength => _hasData ? data.timeLength : null;
  @override
  BlockConfigMixin get blockConfig => plPlayerController;
  @override
  Player? get player => plPlayerController.videoPlayerController;
  @override
  bool get isFullScreen => plPlayerController.isFullScreen.value;
  @override
  bool get autoPlay => _autoPlay.value;
  set autoPlay(bool value) => _autoPlay.value = value;
  @override
  bool get preInitPlayer => plPlayerController.preInitPlayer;
  @override
  int get currPosInMilliseconds =>
      defaultST?.inMilliseconds ?? plPlayerController.positionInMilliseconds;
  @override
  Future<void> onSeek(Duration duration) => plPlayerController.seekTo(duration);

  @override
  Widget buildItem(Object item, Animation<double> animation) {
    final theme = ThemeUtils.theme;
    return Align(
      alignment: Alignment.centerLeft,
      child: SlideTransition(
        position: animation.drive(
          Tween<Offset>(
            begin: const Offset(-1.0, 0.0),
            end: Offset.zero,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: GestureDetector(
            onHorizontalDragUpdate: (DragUpdateDetails details) {
              if (details.delta.dx < 0) {
                onRemoveItem(listData.indexOf(item), item);
              }
            },
            child: SearchText(
              bgColor: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.8,
              ),
              textColor: theme.colorScheme.onSecondaryContainer,
              padding: const .symmetric(horizontal: 8, vertical: 4),
              fontSize: 14,
              text: item is SegmentModel
                  ? '跳过: ${item.segmentType.shortTitle}'
                  : '上次看到第${(item as int) + 1}P，点击跳转',
              onTap: (_) {
                if (item is int) {
                  try {
                    final part = ugcIntroCtr.videoDetail.value.pages![item];
                    ugcIntroCtr.onChangeEpisode(part);
                    SmartDialog.showToast('已跳至第${item + 1}P');
                  } catch (e) {
                    if (kDebugMode) debugPrint('$e');
                    SmartDialog.showToast('跳转失败');
                  }
                  onRemoveItem(listData.indexOf(item), item);
                } else if (item is SegmentModel) {
                  onSkip(item);
                  onRemoveItem(listData.indexOf(item), item);
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  ({int mode, int fontSize, Color color})? dmConfig;
  String? savedDanmaku;

  /// 发送弹幕
  Future<void> showShootDanmakuSheet() async {
    if (plPlayerController.dmState.contains(cid.value)) {
      SmartDialog.showToast('UP主已关闭弹幕');
      return;
    }
    final isPlaying =
        _autoPlay.value && plPlayerController.playerStatus.isPlaying;
    if (isPlaying) {
      await plPlayerController.pause();
      if (isClosed) return;
    }
    await Get.key.currentState!.push(
      PublishRoute(
        pageBuilder: (buildContext, animation, secondaryAnimation) {
          final child = SendDanmakuPanel(
            cid: cid.value,
            bvid: bvid,
            progress: plPlayerController.positionInMilliseconds,
            initialValue: savedDanmaku,
            onSave: (danmaku) => savedDanmaku = danmaku,
            onSuccess: (danmakuModel) {
              savedDanmaku = null;
              plPlayerController.danmakuController?.addDanmaku(danmakuModel);
            },
            dmConfig: dmConfig,
            onSaveDmConfig: (dmConfig) => this.dmConfig = dmConfig,
          );
          if (plPlayerController.darkVideoPage) {
            return Theme(data: ThemeUtils.darkTheme, child: child);
          }
          return child;
        },
      ),
    );
    if (isClosed) return;
    if (isPlaying) {
      plPlayerController.play();
    }
  }

  VideoItem findVideoByQa(int qa, {bool setCodecs = false}) {
    /// 根据currentVideoQa和currentDecodeFormats 重新设置videoUrl
    var videoList = data.dash!.video!.where((i) => i.id == qa).toList();
    if (videoList.isEmpty) {
      videoList = data.dash!.video!;
    }

    final effectivePreferCodecs = PlatformUtils.isOhos
        ? OhosCodecCapability.resolvePreferredCodecs(
            preferCodecs,
            isDefaultSetting: OhosCodecCapability.isDefaultPreferCodecsSetting(
              preferCodecs,
            ),
            height: videoList.first.height ?? (qa >= 120 ? 2160 : null),
          )
        : preferCodecs;

    final currentCodes = currentDecodeFormats.codes;
    VideoItem? bestVideo;
    int bestIndex = effectivePreferCodecs.length;
    for (final video in videoList) {
      final codecs = video.codecs;
      if (codecs == null || codecs.isEmpty) continue;
      if (currentCodes.any(codecs.startsWith)) {
        return video;
      }
      for (int i = 0; i < bestIndex; i++) {
        if (effectivePreferCodecs[i].codes.any(codecs.startsWith)) {
          bestIndex = i;
          bestVideo = video;
          break;
        }
      }
    }

    if (setCodecs) {
      if (bestIndex < effectivePreferCodecs.length) {
        currentDecodeFormats = effectivePreferCodecs[bestIndex];
      } else {
        final firstCodecs = videoList.first.codecs;
        currentDecodeFormats = firstCodecs != null && firstCodecs.isNotEmpty
            ? VideoDecodeFormatType.fromString(firstCodecs)
            : VideoDecodeFormatType.AVC;
      }
    }

    return bestVideo ?? videoList.first;
  }

  /// 更新画质、音质
  void updatePlayer() {
    if (!_hasData ||
        data.dash?.video == null ||
        data.dash!.video!.isEmpty) {
      return;
    }
    final currentVideoQa = this.currentVideoQa.value;
    if (currentVideoQa == null) return;
    final wasPlaying = plPlayerController.playerStatus.isPlaying;
    final pos = plPlayerController.videoPlayerController?.state.position;
    if (!plPlayerController.processing && pos != null && pos > Duration.zero) {
      playedTime = pos;
    }
    plPlayerController
      ..isBuffering.value = false
      ..buffered.value = 0;

    firstVideo = findVideoByQa(currentVideoQa.code, setCodecs: true);
    videoUrl = VideoUtils.getCdnUrl(firstVideo.playUrls);

    /// 根据currentAudioQa 重新设置audioUrl
    final audioList = data.dash?.audio;
    if (currentAudioQa != null && audioList != null && audioList.isNotEmpty) {
      final firstAudio = audioList.firstWhere(
        (i) => i.id == currentAudioQa!.code,
        orElse: () => audioList.first,
      );
      audioUrl = VideoUtils.getCdnUrl(firstAudio.playUrls, isAudio: true);
    }

    playerInit(autoplay: wasPlaying);
  }

  Future<void>? initPlayerIfNeeded(bool autoFullScreenFlag) {
    // 播放器由所有视频页共用，本页已关闭或被其他视频页盖住时不再初始化，
    // 返回本页时由 didPopNext 重新初始化
    final owner = PlPlayerController.playOwner?.tag;
    if (isClosed || (owner != null && owner != heroTag)) return null;

    if (_autoPlay.value ||
        (plPlayerController.preInitPlayer && !plPlayerController.processing) &&
            (isFileSource
                ? true
                : videoPlayerKey.currentState?.mounted == true)) {
      return playerInit(
        autoFullScreenFlag: autoFullScreenFlag && _autoPlay.value,
      );
    }
    return null;
  }

  int _playerInitGen = 0;

  Future<void> _onRefreshSource() {
    if (isClosed) return Future.value();
    return queryVideoUrl(fromReset: true);
  }

  Future<void> _onReapplySubtitles() {
    if (isClosed) return Future.value();
    return setSubtitle(_desiredSubtitleIndex);
  }

  Future<void> playerInit({
    bool? autoplay,
    bool autoFullScreenFlag = false,
  }) async {
    final initGen = ++_playerInitGen;
    final reqCid = cid.value;
    Duration? seek = defaultST ?? playedTime;
    if (seek == .zero) seek = null;
    seek ??= getFirstSegment();
    plPlayerController
      ..onRefreshSource = _onRefreshSource
      ..onReapplySubtitles = _onReapplySubtitles;
    await plPlayerController.setDataSource(
      isFileSource
          ? FileSource.fromEntry(entry)
          : NetworkSource(videoSource: videoUrl!, audioSource: audioUrl),
      seekTo: seek,
      duration: timeLength == null
          ? null
          : Duration(milliseconds: timeLength!),
      isVertical: isVertical.value,
      aid: aid,
      bvid: bvid,
      cid: reqCid,
      autoplay: autoplay ?? _autoPlay.value,
      epid: isUgc ? null : epId,
      seasonId: isUgc ? null : seasonId,
      pgcType: isUgc ? null : pgcType,
      videoType: videoType,
      onInit: () {
        if (isClosed || initGen != _playerInitGen || cid.value != reqCid) {
          return;
        }
        videoState.value = true;
        setSubtitle(_desiredSubtitleIndex);
      },
      width: firstVideo.width,
      height: firstVideo.height,
      volume: volume,
      autoFullScreenFlag: autoFullScreenFlag,
      rotate: _rotate,
    );

    if (isClosed || initGen != _playerInitGen || cid.value != reqCid) return;

    if (plPlayerController.enableBlock) {
      initSkip();
    }

    if (!isFileSource) {
      if (vttSubtitlesIndex.value == -1) {
        _queryPlayInfo();
      }

      if (plPlayerController.showDmChart && dmTrend.value == null) {
        _getDmTrend();
      }
    }

    defaultST = null;
  }

  bool isQuerying = false;
  int _queryToken = 0;
  int? _queryingCid;

  final languages = Rxn<List<LanguageItem>>();
  final currLang = Rxn<String>();
  void setLanguage(String language) {
    if (currLang.value == language) return;
    if (!isLoginVideo) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    currLang.value = language;
    queryVideoUrl(fromReset: true);
  }

  Future<LoadingState<PlayUrlModel>> _getVideoUrl(int quality) {
    return VideoHttp.videoUrl(
      cid: cid.value,
      bvid: bvid,
      qn: quality,
      epid: epId,
      seasonId: seasonId,
      tryLook: plPlayerController.tryLook,
      videoType: _actualVideoType ?? videoType,
      language: currLang.value,
      voiceBalance: plPlayerController.enableAudioNormalization,
    );
  }

  Future<void> _supplementVideoQualities() async {
    final reqCid = cid.value;
    final reqToken = _queryToken;
    final quality = data.missingVideoQualityBelowHighest;
    if (quality == -1) return;
    final result = await _getVideoUrl(quality);
    if (isClosed || reqToken != _queryToken || cid.value != reqCid) return;
    if (result case Success(:final response)) {
      data.dash?.video?.merge(response.dash?.video);
    }
  }

  Volume? volume;

  // 视频链接
  /// TODO: merge [DownloadHttp.getVideoUrl].
  Future<void> queryVideoUrl({
    bool fromReset = false,
    bool autoFullScreenFlag = false,
  }) async {
    if (isFileSource) {
      return initPlayerIfNeeded(autoFullScreenFlag);
    }
    final reqCid = cid.value;
    if (isQuerying && !fromReset && _queryingCid == reqCid) {
      return;
    }
    final token = ++_queryToken;
    _queryingCid = reqCid;
    isQuerying = true;
    try {
      await _queryVideoUrl(fromReset, autoFullScreenFlag, token);
    } finally {
      if (token == _queryToken) {
        isQuerying = false;
        _queryingCid = null;
      }
    }
  }

  @pragma('vm:prefer-inline')
  Future<void> _queryVideoUrl(
    bool fromReset,
    bool autoFullScreenFlag,
    int token,
  ) async {
    final reqCid = cid.value;
    if (plPlayerController.enableSponsorBlock && isBlock && !fromReset) {
      querySponsorBlock(bvid: bvid, cid: reqCid);
    }
    if (PlatformUtils.isMobile || Platform.isLinux) {
      final isWiFi = await ConnectivityUtils.isWiFi;
      if (isClosed || token != _queryToken || cid.value != reqCid) return;
      if (plPlayerController.cacheVideoQa == null) {
        plPlayerController
          ..cacheVideoQa = isWiFi
              ? Pref.defaultVideoQa
              : Pref.defaultVideoQaCellular
          ..cacheAudioQa = isWiFi
              ? Pref.defaultAudioQa
              : Pref.defaultAudioQaCellular;
      }
      preferCodecs = isWiFi ? Pref.preferCodecs : Pref.preferCodecsCellular;
    }

    final PlayUrlModel? prefetched = (PlatformUtils.isOhos && !fromReset)
        ? OhosPreloadHelper.takePrefetchedPlayUrl(reqCid)
        : null;
    final LoadingState<PlayUrlModel> result = prefetched != null
        ? Success(prefetched)
        : await _getVideoUrl(VideoQuality.hdrVivid.code);
    if (isClosed || token != _queryToken || cid.value != reqCid) return;

    if (result case Success(:final response)) {
      data = response;
      _hasData = true;
      if (prefetched == null && data.dash != null) {
        await _supplementVideoQualities();
        if (isClosed || token != _queryToken || cid.value != reqCid) return;
      }

      languages.value = data.language?.items;
      currLang.value = data.curLanguage;

      volume = data.volume;

      if (!fromReset) {
        final progress = args.remove('progress');
        if (progress != null) {
          defaultST = Duration(milliseconds: progress);
        } else {
          defaultST = Duration(milliseconds: data.lastPlayTime);
        }
      }

      if (!isUgc && !fromReset && plPlayerController.enablePgcSkip) {
        if (data.clipInfoList case final clipInfoList?) {
          resetBlock();
          handleSBData(clipInfoList);
        }
      }

      if (data.acceptDesc?.contains('试看') == true) {
        SmartDialog.showToast(
          '该视频为专属视频，仅提供试看',
          displayTime: const Duration(seconds: 3),
        );
      }
      final dash = data.dash;
      if (dash == null) {
        if (data.durl case final durl? when durl.isNotEmpty) {
          // it will cause all files to be opened simultaneously
          if (durl.length > 1) {
            // TODO: refa
            final sb = StringBuffer('edl://!no_chapters;');
            for (var i in durl) {
              final video = VideoUtils.getCdnUrl(i.playUrls);
              sb.write(
                '%${video.length}%$video,length=${(i.length ?? 0) / 1000};',
              );
            }
            videoUrl = sb.toString();
          } else {
            videoUrl = VideoUtils.getCdnUrl(durl.single.playUrls);
          }

          audioUrl = '';
          currentAudioQa = null;

          // 实际为FLV/MP4格式，但已被淘汰，这里仅做兜底处理
          final quality = data.quality ?? VideoQuality.clear480.code;
          final videoQuality = VideoQuality.fromFormat(
            quality,
            data.supportFormats,
          );
          firstVideo = VideoItem(
            id: quality,
            baseUrl: videoUrl,
            codecs: 'avc1',
            quality: videoQuality,
          );
          _setVideoHeight();
          currentDecodeFormats = VideoDecodeFormatType.AVC;
          currentVideoQa.value = videoQuality;
          await initPlayerIfNeeded(autoFullScreenFlag);
          return;
        } else {
          SmartDialog.showToast('视频资源不存在');
          final hasActivePlayer =
              fromReset &&
              videoState.value &&
              plPlayerController.videoPlayerController != null;
          if (!hasActivePlayer) {
            _autoPlay.value = false;
            videoState.value = false;
            if (plPlayerController.isFullScreen.value) {
              plPlayerController.triggerFullScreen(status: false);
            }
          }
          return;
        }
      }

      final video = dash.video;
      if (video == null || video.isEmpty) {
        Utils.reportError(
          'null or empty dash video:\n'
          'bvid: $bvid, cid: $cid, seasonId: $seasonId, epId: $epId, '
          'videoType: $_actualVideoType',
        );
        return;
      }
      final cacheVideoQa =
          plPlayerController.cacheVideoQa ?? Pref.defaultVideoQa;
      final (
        int targetQuality,
        FormatItem targetFormat,
        VideoDecodeFormatType targetDecode,
        VideoItem targetVideo,
      ) = VideoUtils.findTargetVideo(
        video,
        cacheVideoQa,
        response.acceptQuality,
        response.supportFormats ?? const <FormatItem>[],
        preferCodecs,
      );
      firstVideo = targetVideo;
      currentDecodeFormats = targetDecode;
      currentVideoQa.value = VideoQuality.fromCode(targetQuality);
      _setVideoHeight();
      videoUrl = VideoUtils.getCdnUrl(firstVideo.playUrls);

      AudioItem? firstAudio;
      final audioList = dash.audio;
      if (audioList != null && audioList.isNotEmpty) {
        firstAudio = VideoUtils.findTargetAudio(
          audioList,
          plPlayerController.cacheAudioQa,
        );
        audioUrl = VideoUtils.getCdnUrl(firstAudio.playUrls, isAudio: true);
        currentAudioQa = AudioQuality.fromCode(firstAudio.id);
      } else {
        audioUrl = '';
        currentAudioQa = null;
      }
      await initPlayerIfNeeded(autoFullScreenFlag);
      if (isClosed || token != _queryToken || cid.value != reqCid) return;
      if (prefetched != null) {
        unawaited(_supplementVideoQualities());
      }
    } else {
      final hasActivePlayer =
          fromReset &&
          videoState.value &&
          plPlayerController.videoPlayerController != null;
      if (!hasActivePlayer) {
        _autoPlay.value = false;
        videoState.value = false;
        if (plPlayerController.isFullScreen.value) {
          plPlayerController.triggerFullScreen(status: false);
        }
      }
      result.toast();
    }
  }

  late final List<PostSegmentModel> postList = <PostSegmentModel>[];
  void onBlock(BuildContext context) {
    if (postList.isEmpty) {
      postList.add(
        PostSegmentModel(
          segment: Pair(
            first: 0,
            second: plPlayerController.positionInMilliseconds / 1000,
          ),
          category: SegmentType.sponsor,
          actionType: ActionType.skip,
        ),
      );
    }
    if (plPlayerController.isFullScreen.value || showVideoSheet) {
      final child = PostPanel(
        enableSlide: false,
        videoDetailController: this,
        plPlayerController: plPlayerController,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: plPlayerController.darkVideoPage
            ? Theme(data: ThemeUtils.darkTheme, child: child)
            : child,
      );
    } else {
      childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => PostPanel(
          videoDetailController: this,
          plPlayerController: plPlayerController,
        ),
      );
    }
  }

  late final showVP = true.obs;
  late final viewPointList = <ViewPointSegment>[].obs;

  final RxList<Subtitle> subtitles = RxList<Subtitle>();
  final Map<int, SubtitleData> vttSubtitles = {};
  late final vttSubtitlesIndex = (-1).obs;
  int _desiredSubtitleIndex = 0;
  int _subtitleReqGen = 0;

  Future<void> _enableAutoSubtitleIfMuted(int reqCid) async {
    try {
      if ((await FlutterVolumeController.getVolume() ?? 0.0) <= 0.0 &&
          !isClosed &&
          cid.value == reqCid &&
          vttSubtitlesIndex.value == 0 &&
          _desiredSubtitleIndex == 0) {
        _desiredSubtitleIndex = 1;
        vttSubtitlesIndex.value = 1;
        if (videoState.value) {
          await setSubtitle(1);
        }
      }
    } catch (_) {}
  }

  Future<SubtitleData?> loadFileSubtitle({
    required String path,
    required String fileName,
    int? cacheIndex,
  }) async {
    final reqCid = cid.value;
    SubtitleData? data;
    try {
      final file = File(path);
      // ignore: avoid_slow_async_io
      if (!await file.exists()) {
        if (!isClosed && cid.value == reqCid) {
          SmartDialog.showToast('字幕文件不存在或已损坏');
        }
        return null;
      }
      if (isClosed || cid.value != reqCid) return null;
      if (SubtitleUtils.isJson(fileName)) {
        final stream = file.openRead().transform(utf8.decoder);
        final buffer = StringBuffer();
        await for (final chunk in stream) {
          if (isClosed || cid.value != reqCid) return null;
          buffer.write(chunk);
        }
        if (isClosed || cid.value != reqCid) return null;
        String sub = buffer.toString();
        sub = await compute(_decodeJsonSubtitleToVtt, sub);
        if (isClosed || cid.value != reqCid) return null;
        data = (isData: true, id: sub);
      } else {
        data = (isData: false, id: path);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('loadFileSubtitle: $e');
      if (!isClosed && cid.value == reqCid) {
        SmartDialog.showToast('字幕文件不存在或已损坏');
      }
      return null;
    }
    if (cacheIndex != null) {
      vttSubtitles[cacheIndex] = data;
    }
    return data;
  }

  // 设定字幕轨道
  Future<void> setSubtitle(int index) async {
    final reqCid = cid.value;
    final reqGen = ++_subtitleReqGen;
    if (index <= 0) {
      _desiredSubtitleIndex = 0;
      await plPlayerController.videoPlayerController?.setSubtitleTrack(.no());
      if (isClosed || cid.value != reqCid || reqGen != _subtitleReqGen) return;
      if (vttSubtitlesIndex.value != -1 || index < 0) {
        vttSubtitlesIndex.value = index;
      }
      return;
    }

    if (index - 1 >= subtitles.length) return;
    _desiredSubtitleIndex = index;
    var subtitle = vttSubtitles[index - 1];
    if (subtitle == null) {
      final rawSub = subtitles[index - 1];
      if (rawSub is LocalSubtitle) {
        subtitle = await loadFileSubtitle(
          path: rawSub.path,
          fileName: PathUtils.subtitleExt,
          cacheIndex: index - 1,
        );
        if (isClosed || cid.value != reqCid || reqGen != _subtitleReqGen) {
          return;
        }
      } else {
        final url = rawSub.subtitleUrl;
        if (url == null || url.isEmpty) return;
        final result = await VideoHttp.getSubtitles(url);
        if (isClosed || cid.value != reqCid) return;
        if (result != null) {
          subtitle = (isData: true, id: result);
          if (index - 1 < subtitles.length &&
              identical(subtitles[index - 1], rawSub)) {
            vttSubtitles[index - 1] = subtitle;
          }
        } else {
          return;
        }
        if (reqGen != _subtitleReqGen) return;
      }
    }
    if (subtitle == null) return;
    await _setSub(index, subtitle, reqCid, reqGen);
  }

  Future<void> _setSub(
    int index,
    SubtitleData subtitle,
    int reqCid,
    int reqGen,
  ) async {
    if (isClosed ||
        cid.value != reqCid ||
        reqGen != _subtitleReqGen ||
        index - 1 >= subtitles.length) {
      return;
    }
    final sub = subtitles[index - 1];

    String subUri = subtitle.id;
    if (subtitle.isData) {
      subUri = 'memory://$subUri';
    }
    await plPlayerController.videoPlayerController?.setSubtitleTrack(
      SubtitleTrack(subUri, sub.lanDoc, sub.lan, uri: true),
    );
    if (isClosed || cid.value != reqCid || reqGen != _subtitleReqGen) return;
    vttSubtitlesIndex.value = index;
  }

  // interactive video
  int? graphVersion;
  EdgeInfoData? steinEdgeInfo;
  late final RxBool showSteinEdgeInfo = false.obs;

  Future<void> getSteinEdgeInfo([int? edgeId]) async {
    final reqBvid = bvid;
    final reqCid = cid.value;
    steinEdgeInfo = null;
    try {
      final res = await Request().get(
        '/x/stein/edgeinfo_v2',
        queryParameters: {
          'bvid': reqBvid,
          'graph_version': graphVersion,
          'edge_id': ?edgeId,
        },
        options: Options(extra: const {'silent': true}),
      );
      if (isClosed || bvid != reqBvid || cid.value != reqCid) return;
      if (res.data['code'] == 0) {
        steinEdgeInfo = EdgeInfoData.fromJson(res.data['data']);
      } else {
        if (kDebugMode) {
          debugPrint('getSteinEdgeInfo error: ${res.data['message']}');
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('getSteinEdgeInfo: $e');
    }
  }

  late bool continuePlayingPart = Pref.continuePlayingPart;

  Future<void> _queryPlayInfo() async {
    final reqCid = cid.value;
    vttSubtitles.clear();
    _desiredSubtitleIndex = 0;
    vttSubtitlesIndex.value = 0;
    if (plPlayerController.showViewPoints) {
      viewPointList.clear();
    }
    final res = await VideoHttp.playInfo(
      bvid: bvid,
      cid: reqCid,
      seasonId: seasonId,
      epId: epId,
    );
    if (isClosed || cid.value != reqCid) return;
    if (res case Success(:final response)) {
      // interactive video
      if (isUgc && graphVersion == null) {
        try {
          if (ugcIntroCtr.videoDetail.value.rights?.isSteinGate == 1) {
            graphVersion = response.interaction?.graphVersion;
            getSteinEdgeInfo();
          }
        } catch (e) {
          if (kDebugMode) debugPrint('handle stein: $e');
        }
      }

      if (isUgc && continuePlayingPart) {
        continuePlayingPart = false;
        final lastCid = response.lastPlayCid;
        if (lastCid != null && lastCid != 0 && lastCid != cid.value) {
          try {
            final pages = ugcIntroCtr.videoDetail.value.pages;
            if (pages != null && pages.length > 1) {
              final index = pages.indexWhere((item) => item.cid == lastCid);
              if (index != -1) {
                onAddItem(index);
              }
            }
          } catch (_) {}
        }
      }

      if (plPlayerController.showViewPoints &&
          response.viewPoints?.firstOrNull?.type == 2) {
        try {
          final duration = (data.timeLength! / 1000);
          viewPointList.value = response.viewPoints!
              .map((e) => e.toSegment(duration))
              .toList();
        } catch (_) {}
      }

      if (response.subtitle?.subtitles case final sub? when (sub.isNotEmpty)) {
        _setSubtitle(sub);
      } else if (!Accounts.main.isLogin) {
        final res = await DmGrpc.dmView(aid, reqCid);
        if (isClosed || cid.value != reqCid) return;
        if (res case Success(:final response)) {
          if (DmGrpc.dmViewToSubtitle(response) case final sub?
              when (sub.isNotEmpty)) {
            _setSubtitle(sub);
          }
        }
      }
    }
  }

  Future<void> _setSubtitle(List<Subtitle> sub) async {
    final reqCid = cid.value;
    subtitles.value = sub;
    final idx = switch (Pref.subtitlePreferenceV2) {
      .off => 0,
      .on => 1,
      .withoutAi => sub.first.lan.startsWith('ai') ? 0 : 1,
      .auto =>
        !sub.first.lan.startsWith('ai') ||
                (PlatformUtils.isMobile &&
                    (await FlutterVolumeController.getVolume() ?? 0.0) <= 0.0)
            ? 1
            : 0,
    };
    if (isClosed || cid.value != reqCid) return;
    await setSubtitle(idx);
  }

  void updateMediaListHistory(int aid) {
    if (args['sortField'] != null) {
      VideoHttp.medialistHistory(
        desc: _mediaDesc ? 1 : 0,
        oid: aid,
        upperMid: args['mediaId'],
      );
    }
  }

  void makeHeartBeat() {
    if (plPlayerController.enableHeart &&
        !plPlayerController.playerStatus.isCompleted &&
        playedTime != null) {
      try {
        plPlayerController.makeHeartBeat(
          data.timeLength != null
              ? (data.timeLength! - playedTime!.inMilliseconds).abs() <= 1000
                    ? -1
                    : playedTime!.inSeconds
              : playedTime!.inSeconds,
          type: HeartBeatType.completed,
          isManual: true,
          aid: aid,
          bvid: bvid,
          cid: cid.value,
          epid: isUgc ? null : epId,
          seasonId: isUgc ? null : seasonId,
          pgcType: isUgc ? null : pgcType,
          videoType: videoType,
        );
      } catch (_) {}
    }
  }

  @override
  void onClose() {
    if (plPlayerController.onRefreshSource == _onRefreshSource) {
      plPlayerController.onRefreshSource = null;
    }
    if (plPlayerController.onReapplySubtitles == _onReapplySubtitles) {
      plPlayerController.onReapplySubtitles = null;
    }
    if (PlatformUtils.isOhos) {
      OhosPreloadHelper.clearPrefetchedPlayUrl();
      unawaited(OhosPreloadHelper.cancelPreload());
    }
    if (isFileSource) {
      cacheLocalProgress();
    }
    cid.close();
    introScrollCtr?.dispose();
    introScrollCtr = null;
    for (final ctr in _pendingDisposeTabControllers) {
      ctr.dispose();
    }
    _pendingDisposeTabControllers.clear();
    tabCtr.dispose();
    _nestedScrollController?.dispose();
    subtitles.clear();
    vttSubtitles.clear();
    _toolbarAnimCtr?.dispose();
    _toolbarAnimCtr = null;
    onShowSettingSheet = null;
    super.onClose();
  }

  void onReset({bool isStein = false}) {
    if (isFileSource) {
      cacheLocalProgress();
    }

    playedTime = null;
    defaultST = null;
    _ohosPreloadedForCid = null;
    _hasData = false;
    videoUrl = null;
    audioUrl = null;
    currentAudioQa = null;

    // danmaku
    savedDanmaku = null;

    // subtitle
    _subtitleReqGen++;
    _desiredSubtitleIndex = 0;
    subtitles.clear();
    vttSubtitlesIndex.value = -1;
    vttSubtitles.clear();

    // sponsor block
    postList.clear();
    if (blockConfig.enableBlock) {
      resetBlock();
    }

    // view point
    if (plPlayerController.showViewPoints) {
      viewPointList.clear();
    }

    // volume
    volume = null;

    if (!isFileSource) {
      // language
      languages.value = null;
      currLang.value = null;

      // dm trend
      if (plPlayerController.showDmChart) {
        dmTrend.value = null;
      }

      // interactive video
      if (!isStein) {
        graphVersion = null;
      }
      steinEdgeInfo = null;
      showSteinEdgeInfo.value = false;
    }
  }

  late final Rx<LoadingState<List<double>>?> dmTrend =
      Rx<LoadingState<List<double>>?>(null);
  late final RxBool showDmTrendChart = true.obs;

  Future<void> _getDmTrend() async {
    final reqCid = cid.value;
    dmTrend.value = LoadingState<List<double>>.loading();
    try {
      final res = await Request().get(
        'https://bvc.bilivideo.com/pbp/data',
        queryParameters: {
          'aid': aid,
          'bvid': bvid,
          'cid': reqCid,
          'r': 'loader',
        },
        options: Options(
          headers: {
            'user-agent': BrowserUa.pc,
            'origin': 'https://www.bilibili.com',
            'referer': 'https://www.bilibili.com/video/$bvid',
          },
          extra: const {'silent': true},
        ),
      );
      if (isClosed || cid.value != reqCid) return;
      dynamic json;
      try {
        json = (res.data['modules'] as List).first['params']['data'];
      } catch (_) {
        json = res.data;
      }
      final data = PbpData.fromJson(json);
      final stepSec = data.stepSec ?? 0;
      if (stepSec != 0 && data.events?.eDefault?.isNotEmpty == true) {
        dmTrend.value = Success(data.events!.eDefault!);
        return;
      }
      dmTrend.value = const Error(null);
    } catch (e) {
      if (isClosed || cid.value != reqCid) return;
      dmTrend.value = const Error(null);
      if (kDebugMode) debugPrint('_getDmTrend: $e');
    }
  }

  void showNoteList(BuildContext context) {
    String? title;
    try {
      title = ugcIntroCtr.videoDetail.value.title;
    } catch (_) {}
    if (plPlayerController.isFullScreen.value || showVideoSheet) {
      final child = NoteListPage(
        oid: aid,
        enableSlide: false,
        heroTag: heroTag,
        isStein: graphVersion != null,
        title: title,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: plPlayerController.darkVideoPage
            ? Theme(data: ThemeUtils.darkTheme, child: child)
            : child,
      );
    } else {
      childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => NoteListPage(
          oid: aid,
          heroTag: heroTag,
          isStein: graphVersion != null,
          title: title,
        ),
      );
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  bool onSkipSegment() {
    try {
      if (plPlayerController.enableBlock) {
        if (listData.lastOrNull case final SegmentModel item) {
          onSkip(item);
          onRemoveItem(listData.indexOf(item), item);
          return true;
        }
      }
    } catch (e, s) {
      Utils.reportError(e, s);
    }
    return false;
  }

  void toAudioPage() {
    int? id;
    int? extraId;
    PlaylistSource from = .UP_ARCHIVE;
    if (isPlayAll) {
      id = args['mediaId'];
      extraId = sourceType.extraId;
      from = sourceType.playlistSource!;
    } else if (isUgc) {
      try {
        id = ugcIntroCtr.videoDetail.value.ugcSeason?.id;
        if (id != null) {
          extraId = 8;
          from = .MEDIA_LIST;
        }
      } catch (_) {}
    }
    final audioUrl = this.audioUrl;
    AudioPage.toAudioPage(
      itemType: 1,
      id: id,
      oid: aid,
      subId: [cid.value],
      from: from,
      heroTag: _autoPlay.value ? heroTag : null,
      start: playedTime,
      audioUrl: audioUrl,
      grpc: audioUrl != null && BiliStreamEngine.isGrpcStreamUrl(audioUrl),
      extraId: extraId,
      offline: isFileSource,
      playlist: isFileSource
          ? List<BiliDownloadEntryInfo>.from(localIntroCtr.list)
          : null,
      index: isFileSource ? localIntroCtr.index.rawValue : null,
    );
  }

  Future<void> onDownload(BuildContext context) async {
    VideoDetailData? videoDetail;
    List<ugc.BaseEpisodeItem>? episodes;
    PgcInfoModel? pgcItem;
    if (isUgc) {
      try {
        videoDetail = ugcIntroCtr.videoDetail.value;
        if (videoDetail.ugcSeason?.sections case final sections?) {
          episodes = <ugc.BaseEpisodeItem>[];
          for (final i in sections) {
            if (i.episodes case final e?) {
              episodes.addAll(e);
            }
          }
        } else {
          episodes = videoDetail.pages;
        }
      } catch (e, s) {
        if (kDebugMode) {
          debugPrint('download ugc: $e\n\n$s');
        }
      }
    } else {
      try {
        pgcItem = pgcIntroCtr.pgcItem;
        episodes = pgcItem.episodes;
      } catch (e, s) {
        if (kDebugMode) {
          debugPrint('download pgc: $e\n\n$s');
        }
      }
    }
    if (episodes != null && episodes.isNotEmpty) {
      final downloadService = Get.find<DownloadService>();
      await downloadService.waitForInitialization;
      if (!context.mounted) {
        return;
      }
      final Set<int> cidSet = downloadService.downloadList
          .followedBy(downloadService.waitDownloadQueue)
          .map((e) => e.cid)
          .toSet();
      final targetCid = isUgc && videoDetail?.hasSeason == true
          ? ugcIntroCtr.seasonCid ?? cid.value
          : cid.value;
      final index = episodes.indexWhere((e) => e.cid == targetCid);

      showModalBottomSheet(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        constraints: const BoxConstraints(),
        builder: (context) {
          final maxChildSize =
              PlatformUtils.isMobile && !MediaQuery.isPortraitOf(context)
              ? 1.0
              : 0.7;
          final child = DraggableScrollableSheet(
            snap: true,
            expand: false,
            minChildSize: 0,
            snapSizes: [maxChildSize],
            maxChildSize: maxChildSize,
            initialChildSize: maxChildSize,
            builder: (context, scrollController) => DownloadPanel(
              index: index,
              videoDetail: videoDetail,
              pgcItem: pgcItem,
              episodes: episodes!,
              scrollController: scrollController,
              videoDetailController: this,
              heroTag: heroTag,
              ugcIntroController: isUgc ? ugcIntroCtr : null,
              cidSet: cidSet,
            ),
          );
          return ModalBottomSheetLayout.width(child: child);
        },
      );
    }
  }

  void editPlayUrl() {
    String videoUrl = this.videoUrl ?? '';
    String audioUrl = this.audioUrl ?? '';
    Widget textField({
      required String label,
      required String initialValue,
      required ValueChanged<String> onChanged,
    }) => TextFormField(
      minLines: 1,
      maxLines: 3,
      onChanged: onChanged,
      initialValue: initialValue,
      decoration: InputDecoration(
        label: Text(label),
        border: const OutlineInputBorder(),
      ),
    );
    showDialog(
      context: Get.context!,
      builder: (context) => AlertDialog(
        scrollable: true,
        constraints: Style.dialogFixedConstraints,
        title: const Text('播放地址'),
        content: Column(
          spacing: 20,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            textField(
              label: 'Video Url',
              initialValue: videoUrl,
              onChanged: (value) => videoUrl = value,
            ),
            textField(
              label: 'Audio Url',
              initialValue: audioUrl,
              onChanged: (value) => audioUrl = value,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          TextButton(
            onPressed: () {
              Get.back();
              this.videoUrl = videoUrl;
              this.audioUrl = audioUrl;
              playerInit();
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> onCast() async {
    SmartDialog.showLoading();
    final LoadingState<PlayUrlModel> res;
    try {
      res = await VideoHttp.tvPlayUrl(
        cid: cid.value,
        objectId: epId ?? aid,
        playurlType: epId != null ? 2 : 1,
        qn: currentVideoQa.value?.code,
      );
    } finally {
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
    if (isClosed) return;
    if (res case Success(:final response)) {
      final first = response.durl?.firstOrNull;
      if (first == null || first.playUrls.isEmpty) {
        SmartDialog.showToast('不支持投屏');
        return;
      }
      final url = VideoUtils.getCdnUrl(first.playUrls);

      String? title;
      try {
        if (isUgc) {
          title = Get.find<UgcIntroController>(
            tag: heroTag,
          ).videoDetail.value.title;
        } else {
          title = Get.find<PgcIntroController>(
            tag: heroTag,
          ).videoDetail.value.title;
        }
      } catch (_) {}
      if (kDebugMode) {
        debugPrint(title);
      }
      Get.toNamed(
        '/dlna',
        parameters: {
          'url': url,
          'title': ?title,
        },
      );
    } else {
      res.toast();
    }
  }

  /// HarmonyOS next-episode preloader hook: triggers once per `cid` when
  /// playback enters the final `(2s, 15s]` window on non-live VOD / offline
  /// multi-episode playback so episode transitions adopt the warmed native
  /// player in `<100ms`.
  void maybePreloadNextEpisode(Duration position, Duration duration) {
    if (!PlatformUtils.isOhos || isClosed) return;
    if (plPlayerController.isLive) return;

    final currentCid = cid.value;
    if (_ohosPreloadedForCid == currentCid) return;
    if (plPlayerController.cid != currentCid) return;
    if (duration <= Duration.zero) return;

    final remaining = duration - position;
    if (remaining > const Duration(seconds: 15) ||
        remaining <= const Duration(seconds: 2)) {
      return;
    }

    final playRepeat = plPlayerController.playRepeat;
    if (playRepeat == PlayRepeat.pause ||
        playRepeat == PlayRepeat.singleCycle) {
      return;
    }

    if (steinEdgeInfo
            ?.edges
            ?.questions
            ?.firstOrNull
            ?.choices
            ?.isNotEmpty ==
        true) {
      return;
    }

    _ohosPreloadedForCid = currentCid;

    if (isFileSource) {
      _preloadNextLocalEpisode(currentCid, playRepeat);
    } else {
      unawaited(_preloadNextOnlineEpisode(currentCid, playRepeat));
    }
  }

  String _resolveOhosHwdec() {
    final configured = plPlayerController.hwdec;
    if (configured == null || configured.trim().toLowerCase() == 'no') {
      return 'no';
    }
    return 'auto-safe';
  }

  void _preloadNextLocalEpisode(int currentCid, PlayRepeat playRepeat) {
    if (!Get.isRegistered<LocalIntroController>(tag: heroTag)) return;
    try {
      final localCtr = localIntroCtr;
      final list = localCtr.list;
      if (list.length <= 1) return;
      final currIndex = localCtr.index.value;
      if (currIndex < 0) return;

      int nextIndex = currIndex + 1;
      if (nextIndex >= list.length) {
        if (playRepeat == PlayRepeat.listCycle) {
          nextIndex = 0;
        } else {
          return;
        }
      }

      final nextEntry = list[nextIndex];
      if (nextEntry.cid == currentCid || nextEntry.typeTag == null) return;

      final source = FileSource.fromEntry(nextEntry);
      final onlyAudio =
          plPlayerController.onlyPlayAudio.value &&
          source.audioSource != null &&
          source.audioSource!.isNotEmpty;
      final targetVideoUrl = onlyAudio
          ? source.audioSource!
          : source.videoSource;
      final targetAudioUrl = onlyAudio ? null : source.audioSource;

      double startSeconds = 0.0;
      if (watchProgress.get(nextEntry.cid.toString()) case final int progress?) {
        if (progress > 0 && progress < nextEntry.totalTimeMilli - 400) {
          startSeconds = progress / 1000.0;
        }
      }

      unawaited(
        OhosPreloadHelper.preloadMedia(
          videoUrl: targetVideoUrl,
          audioUrl: targetAudioUrl,
          startSeconds: startSeconds,
          cacheProfile: 'local',
          exactStart: false,
          hwdec: _resolveOhosHwdec(),
        ),
      );
    } catch (_) {}
  }

  ({int cid, String bvid, int? epId, int? seasonId})? _resolveNextOnlineEpisode(
    PlayRepeat playRepeat, {
    bool skipPart = false,
  }) {
    try {
      if (isUgc) {
        if (!Get.isRegistered<UgcIntroController>(tag: heroTag)) return null;
        final ugcCtr = ugcIntroCtr;
        final videoDetail = ugcCtr.videoDetail.value;
        final episodes = <ugc.BaseEpisodeItem>[];
        bool isPart = false;

        if (!skipPart && videoDetail.hasParts) {
          isPart = true;
          episodes.addAll(videoDetail.pages!);
        } else if (isPlayAll) {
          episodes.addAll(mediaList);
        } else if (videoDetail.ugcSeason?.sections case final sections?) {
          for (final section in sections) {
            if (section.episodes case final list?) {
              episodes.addAll(list);
            }
          }
        }

        if (episodes.isEmpty) {
          if (playRepeat == PlayRepeat.autoPlayRelated &&
              plPlayerController.showRelatedVideo) {
            return _resolveNextRelatedEpisode();
          }
          return null;
        }

        final targetCid = skipPart ? ugcCtr.seasonCid : cid.rawValue;
        final currIndex = episodes.indexWhere((e) => e.cid == targetCid);
        if (currIndex == -1) return null;

        int nextIndex = currIndex + 1;
        if (nextIndex >= episodes.length) {
          if (isPart && (isPlayAll || videoDetail.ugcSeason != null)) {
            return _resolveNextOnlineEpisode(playRepeat, skipPart: true);
          }
          if (playRepeat == PlayRepeat.listCycle) {
            nextIndex = 0;
          } else if (playRepeat == PlayRepeat.autoPlayRelated &&
              plPlayerController.showRelatedVideo) {
            return _resolveNextRelatedEpisode();
          } else {
            return null;
          }
        }

        int? nextCid = episodes[nextIndex].cid;
        while (nextCid == null) {
          nextIndex++;
          if (nextIndex >= episodes.length) return null;
          nextCid = episodes[nextIndex].cid;
        }
        if (nextCid == cid.value) return null;

        final nextItem = episodes[nextIndex];
        return (
          cid: nextCid,
          bvid: nextItem.bvid ?? bvid,
          epId: null,
          seasonId: null,
        );
      } else {
        if (!Get.isRegistered<PgcIntroController>(tag: heroTag)) return null;
        final pgcCtr = pgcIntroCtr;
        final episodes = pgcCtr.episodes;
        if (episodes.isEmpty) return null;

        final currIndex = episodes.indexWhere((e) => e.cid == cid.value);
        if (currIndex == -1) return null;

        int nextIndex = currIndex + 1;
        if (nextIndex >= episodes.length) {
          if (playRepeat == PlayRepeat.listCycle) {
            nextIndex = 0;
          } else {
            return null;
          }
        }

        final nextEp = episodes[nextIndex];
        final nextCid = nextEp.cid;
        if (nextCid == null || nextCid == cid.value) return null;
        return (
          cid: nextCid,
          bvid: nextEp.bvid ?? bvid,
          epId: nextEp.epId ?? nextEp.id,
          seasonId: seasonId,
        );
      }
    } catch (_) {
      return null;
    }
  }

  ({int cid, String bvid, int? epId, int? seasonId})?
  _resolveNextRelatedEpisode() {
    if (!Get.isRegistered<RelatedController>(tag: heroTag)) return null;
    final relatedCtr = Get.find<RelatedController>(tag: heroTag);
    if (relatedCtr.loadingState.value case Success(:final response)) {
      final first = response?.firstOrNull;
      final nextCid = first?.cid;
      final nextBvid = first?.bvid;
      if (nextCid != null &&
          nextBvid != null &&
          nextBvid.isNotEmpty &&
          nextCid != cid.value) {
        return (cid: nextCid, bvid: nextBvid, epId: null, seasonId: null);
      }
    }
    return null;
  }

  Future<void> _preloadNextOnlineEpisode(
    int currentCid,
    PlayRepeat playRepeat,
  ) async {
    final nextEp = _resolveNextOnlineEpisode(playRepeat);
    if (nextEp == null) return;

    try {
      final res = await VideoHttp.videoUrl(
        cid: nextEp.cid,
        bvid: nextEp.bvid,
        qn: VideoQuality.hdrVivid.code,
        epid: nextEp.epId,
        seasonId: nextEp.seasonId,
        tryLook: plPlayerController.tryLook,
        videoType: _actualVideoType ?? videoType,
        voiceBalance: plPlayerController.enableAudioNormalization,
      );
      if (isClosed || cid.value != currentCid) return;

      if (res case Success(:final response)) {
        OhosPreloadHelper.cachePrefetchedPlayUrl(nextEp.cid, response);

        String? selectedVideoUrl;
        String? selectedAudioUrl;

        final dash = response.dash;
        if (dash != null) {
          final videos = dash.video;
          if (videos == null || videos.isEmpty) return;
          final cacheVideoQa =
              plPlayerController.cacheVideoQa ?? Pref.defaultVideoQa;
          final (_, _, _, VideoItem targetVideo) = VideoUtils.findTargetVideo(
            videos,
            cacheVideoQa,
            response.acceptQuality,
            response.supportFormats ?? const <FormatItem>[],
            preferCodecs,
          );
          selectedVideoUrl = VideoUtils.getCdnUrl(targetVideo.playUrls);

          final audioList = dash.audio;
          if (audioList != null && audioList.isNotEmpty) {
            final targetAudio = VideoUtils.findTargetAudio(
              audioList,
              plPlayerController.cacheAudioQa,
            );
            selectedAudioUrl = VideoUtils.getCdnUrl(
              targetAudio.playUrls,
              isAudio: true,
            );
          }
        } else if (response.durl case final durl? when durl.length == 1) {
          selectedVideoUrl = VideoUtils.getCdnUrl(durl.single.playUrls);
        }

        if (selectedVideoUrl == null || selectedVideoUrl.isEmpty) return;

        final onlyAudio =
            plPlayerController.onlyPlayAudio.value &&
            selectedAudioUrl != null &&
            selectedAudioUrl.isNotEmpty;
        final effectiveVideoUrl = onlyAudio
            ? selectedAudioUrl
            : selectedVideoUrl;
        final effectiveAudioUrl = onlyAudio
            ? null
            : (selectedAudioUrl != null && selectedAudioUrl.isNotEmpty
                  ? selectedAudioUrl
                  : null);

        final videoBackups = BiliStreamEngine.backupUrlsFor(effectiveVideoUrl);
        final audioBackups = effectiveAudioUrl != null
            ? BiliStreamEngine.backupUrlsFor(effectiveAudioUrl)
            : const <String>[];

        final isGrpc =
            BiliStreamEngine.isGrpcStreamUrl(effectiveVideoUrl) ||
            (effectiveAudioUrl != null &&
                BiliStreamEngine.isGrpcStreamUrl(effectiveAudioUrl));
        final headers = isGrpc
            ? const <String, String>{
                'User-Agent': PlayerUniteGrpc.mediaUserAgent,
              }
            : const <String, String>{
                'User-Agent': BrowserUa.pc,
                'Referer': HttpString.baseUrl,
              };

        final startSeconds = response.lastPlayTime > 0
            ? response.lastPlayTime / 1000.0
            : 0.0;

        if (isClosed || cid.value != currentCid) return;
        await OhosPreloadHelper.preloadMedia(
          videoUrl: effectiveVideoUrl,
          audioUrl: effectiveAudioUrl,
          videoBackups: videoBackups.isEmpty ? null : videoBackups,
          audioBackups: audioBackups.isEmpty ? null : audioBackups,
          headers: headers,
          startSeconds: startSeconds,
          cacheProfile: 'vod',
          exactStart: false,
          hwdec: _resolveOhosHwdec(),
        );
      }
    } catch (_) {}
  }
}
