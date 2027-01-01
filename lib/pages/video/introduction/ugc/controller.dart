import 'dart:async';
import 'dart:math' as math;
import 'dart:math';

import 'package:PiliPlus/common/widgets/scroll_physics.dart' show ReloadMixin;
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models_new/member_card_info/data.dart';
import 'package:PiliPlus/models_new/relation/data.dart';
import 'package:PiliPlus/models_new/video/video_ai_conclusion/model_result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_detail/staff.dart';
import 'package:PiliPlus/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/dynamics_repost/view.dart';
import 'package:PiliPlus/pages/video/related/controller.dart';
import 'package:PiliPlus/pages/video/reply/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/extension/size_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart' show Options;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class UgcIntroController extends CommonIntroController with ReloadMixin {
  late final RxBool expand;
  final RxBool status = true.obs;

  // up主粉丝数
  final Rx<MemberCardInfoData> userStat = MemberCardInfoData().obs;
  // 关注状态 默认未关注
  late final Rx<RelationData> followStatus = Rx(RelationData());
  late final RxMap staffRelations = {}.obs;

  // 是否点踩
  final RxBool hasDislike = false.obs;

  late final showArgueMsg = Pref.showArgueMsg;
  late final enableAi = Pref.enableAi;
  late final horizontalMemberPage = Pref.horizontalMemberPage;

  AiConclusionResult? aiConclusionResult;

  late final Map<int?, bool> seasonFavState = {};

  int? _seasonCid;
  int? get seasonCid => _seasonCid;
  late int _sectionIndex = 0;
  int get sectionIndex => _sectionIndex;
  late int _seasonIndex = 0;
  int get seasonIndex => _seasonIndex;
  late int _partIndex = 0;
  int get partIndex => _partIndex;
  final indexNotifier = ValueNotifier(null);
  Timer? _followStatusTimer;

  @override
  bool get hasEpisodes {
    if (videoDetailCtr.isPlayAll) {
      return videoDetailCtr.mediaList.length > 1;
    }
    return videoDetail.rawValue.hasSeasonOrParts;
  }

  @override
  void onInit() {
    super.onInit();
    final alwaysExpandIntroPanel = Pref.alwaysExpandIntroPanel;
    expand = RxBool(alwaysExpandIntroPanel);
    if (!alwaysExpandIntroPanel && Pref.expandIntroPanelH) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isClosed && !expand.value && !DeviceUtils.size.isPortrait) {
          expand.toggle();
        }
      });
    }
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    videoDetail.value.title = args['title'] is String
        ? args['title'] as String
        : '';
  }

  // 获取视频简介&分p
  @override
  Future<void> queryVideoIntro() async {
    final reqBvid = bvid;
    queryVideoTags();
    final res = await VideoHttp.videoIntro(bvid: reqBvid);
    if (isClosed || reqBvid != bvid) return;
    if (res case Success(:final response)) {
      if (response.redirectUrl != null &&
          videoDetailCtr.epId == null &&
          videoDetailCtr.seasonId == null) {
        PageUtils.viewPgcFromUri(response.redirectUrl!, off: true);
        return;
      }
      notifyVideoDetailChange(
        response,
        cid.value,
        heroTag,
      );
      final currentDetail = videoDetail.value;
      if (currentDetail.ugcSeason?.id == response.ugcSeason?.id) {
        // keep reversed season
        response.ugcSeason = currentDetail.ugcSeason;
      }
      if (currentDetail.cid == response.cid) {
        // keep reversed pages
        response
          ..pages = currentDetail.pages
          ..isPageReversed = currentDetail.isPageReversed;
      }
      videoDetail.value = response;
      updateIndex(data: response);
      try {
        if (videoDetailCtr.cover.value.isEmpty ||
            (videoDetailCtr.videoUrl.isNullOrEmpty &&
                !videoDetailCtr.isQuerying)) {
          videoDetailCtr.cover.value = response.pic ?? '';
        }
        if (videoDetailCtr.showReply) {
          try {
            Get.find<VideoReplyController>(tag: heroTag)
              ..count.value = response.stat?.reply ?? 0
              ..intro = response.desc?.trim();
          } catch (_) {}
        }
      } catch (_) {}
      queryUserStat(response.staff);
    } else {
      res.toast();
      status.value = false;
    }

    if (isLogin) {
      queryAllStatus();
      queryFollowStatus();
    }
  }

  void updateIndex({
    VideoDetailData? data,
    bool force = false,
  }) {
    data ??= videoDetail.rawValue;

    final pages = data.pages;
    if (pages != null && pages.length > 1) {
      final cid = this.cid.rawValue;
      _partIndex = math.max(0, pages.indexWhere((e) => e.cid == cid));
    } else {
      _partIndex = 0;
    }

    final seasonCid = data.isPageReversed
        ? data.pages?.lastOrNull?.cid
        : data.cid;
    if (force || _seasonCid != seasonCid) {
      _seasonCid = seasonCid;
      final season = data.ugcSeason;
      if (season == null) {
        _sectionIndex = 0;
        _seasonIndex = 0;
      } else {
        _sectionIndex = 0;
        _seasonIndex = 0;
        outer:
        for (final (sectionIndex, section)
            in (season.sections ?? const []).indexed) {
          final episodes = section.episodes ?? const [];
          for (final (seasonIndex, episode) in episodes.indexed) {
            if (episode.cid == seasonCid) {
              _sectionIndex = sectionIndex;
              _seasonIndex = seasonIndex;
              break outer;
            }
          }
        }
      }
    }

    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    indexNotifier.notifyListeners();
  }

  // 获取up主粉丝数
  Future<void> queryUserStat(List<Staff>? staff) async {
    final reqBvid = bvid;
    if (staff != null && staff.isNotEmpty) {
      final res = await Request().get(
        Api.relations,
        queryParameters: {'fids': staff.map((item) => item.mid).join(',')},
        options: Options(extra: const {'silent': true}),
      );
      if (isClosed || reqBvid != bvid) return;
      if (res.data case {'code': 0, 'data': final Map data}) {
        staffRelations.assignAll({'status': true, ...data});
      }
    } else {
      final mid = videoDetail.value.owner?.mid;
      if (mid == null) {
        return;
      }
      final res = await MemberHttp.memberCardInfo(mid: mid);
      if (isClosed || reqBvid != bvid) return;
      if (res case Success(:final response)) {
        userStat.value = response;
      }
    }
  }

  Future<void> queryAllStatus() async {
    final reqBvid = bvid;
    final result = await VideoHttp.videoRelation(bvid: reqBvid);
    if (isClosed || reqBvid != bvid) return;
    if (result case Success(:final response)) {
      late final stat = videoDetail.value.stat;
      final like = response.like ?? false;
      final favorite = response.favorite ?? false;
      if (like) {
        stat?.like = max(1, stat.like);
      }
      if (favorite) {
        stat?.favorite = max(1, stat.favorite);
      }
      hasLike.value = like;
      hasDislike.value = response.dislike ?? false;
      coinNum.value = response.coin ?? 0;
      hasFav.value = favorite;
    }
  }

  bool _isTripling = false;
  bool _isLiking = false;
  bool _isDisliking = false;

  @override
  Future<void> onPayCoin(int coin, bool coinWithLike) async {
    final reqBvid = bvid;
    await super.onPayCoin(coin, coinWithLike);
    if (isClosed || reqBvid != bvid) return;
    if (coinWithLike && hasLike.value) {
      hasDislike.value = false;
    }
  }

  // 一键三连
  @override
  Future<void> actionTriple() async {
    feedBack();
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    if (_isTripling) return;
    if (hasLike.value && hasCoin && hasFav.value) {
      // 已点赞、投币、收藏
      SmartDialog.showToast('已三连');
      return;
    }
    _isTripling = true;
    final reqBvid = bvid;
    final maxCoins = isHasCopyright(copyright) ? 2 : 1;
    final delta = (maxCoins - coinNum.value).clamp(0, maxCoins).toInt();
    try {
      final result = await VideoHttp.ugcTriple(bvid: reqBvid);
      if (result case Success(:final response)) {
        if (response.coin == true && delta > 0) {
          GlobalData().afterCoin(delta);
        }
        if (isClosed || reqBvid != bvid) return;
        late final stat = videoDetail.value.stat;
        if (response.like == true && !hasLike.value) {
          stat?.like++;
          hasLike.value = true;
        }
        if (response.coin == true && delta > 0) {
          stat?.coin += delta;
          coinNum.value += delta;
        }
        if (response.fav == true && !hasFav.value) {
          stat?.favorite++;
          hasFav.value = true;
        }
        hasDislike.value = false;
        if (!hasCoin) {
          SmartDialog.showToast('投币失败');
        } else {
          SmartDialog.showToast('三连成功');
        }
      } else if (!isClosed && reqBvid == bvid) {
        result.toast();
      }
    } finally {
      _isTripling = false;
    }
  }

  // （取消）点赞
  @override
  Future<void> actionLikeVideo() async {
    feedBack();
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    if (_isLiking) return;
    if (videoDetail.value.stat == null) {
      return;
    }
    _isLiking = true;
    final reqBvid = bvid;
    final newVal = !hasLike.value;
    try {
      final result = await VideoHttp.likeVideo(bvid: reqBvid, type: newVal);
      if (isClosed || reqBvid != bvid) return;
      if (result case Success(:final response)) {
        SmartDialog.showToast(newVal ? response : '取消赞');
        videoDetail.value.stat?.like += newVal ? 1 : -1;
        hasLike.value = newVal;
        if (newVal) {
          hasDislike.value = false;
        }
      } else {
        result.toast();
      }
    } finally {
      _isLiking = false;
    }
  }

  Future<void> actionDislikeVideo() async {
    feedBack();
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    if (_isDisliking) return;
    _isDisliking = true;
    final reqBvid = bvid;
    final newVal = !hasDislike.value;
    try {
      final res = await VideoHttp.dislikeVideo(
        bvid: reqBvid,
        type: newVal,
      );
      if (isClosed || reqBvid != bvid) return;
      if (res.isSuccess) {
        if (newVal) {
          SmartDialog.showToast('点踩成功');
          hasDislike.value = true;
          if (hasLike.value) {
            videoDetail.value.stat?.like--;
            hasLike.value = false;
          }
        } else {
          SmartDialog.showToast('取消踩');
          hasDislike.value = false;
        }
      } else {
        res.toast();
      }
    } finally {
      _isDisliking = false;
    }
  }

  @override
  int get copyright => videoDetail.value.copyright ?? 1;

  @override
  (Object, int) get getFavRidType => (aid, 2);

  @override
  StatDetail? getStat() => videoDetail.value.stat;

  // 分享视频
  @override
  void actionShareVideo(BuildContext context) {
    final videoDetail = this.videoDetail.value;
    final cid = this.cid.value;
    final partIndex = videoDetail.pages?.indexWhere((e) => e.cid == cid);
    final addIndex = partIndex != null && partIndex > 0;
    final playedTimePos = videoDetailCtr.playedTimePos(addIndex);
    final videoUrl =
        '${HttpString.baseUrl}/video/$bvid/${addIndex ? '?p=${partIndex + 1}' : ''}';
    showDialog(
      context: context,
      builder: (_) => SimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          buildCopyLinkTile(videoUrl, playedTimePos),
          ListTile(
            dense: true,
            title: const Text(
              '其它app打开',
              style: TextStyle(fontSize: 14),
            ),
            onTap: () {
              Get.back();
              PiliAndroidHelper.openUrl(videoUrl);
            },
          ),
          if (PlatformUtils.isMobile)
            ListTile(
              dense: true,
              title: const Text(
                '分享视频',
                style: TextStyle(fontSize: 14),
              ),
              onTap: () {
                Get.back();
                ShareUtils.shareText(
                  '${videoDetail.title ?? ''} '
                  'UP主: ${videoDetail.owner?.name ?? ''}'
                  ' - $videoUrl',
                );
              },
            ),
          if (isLogin)
            ListTile(
              dense: true,
              title: const Text(
                '分享至动态',
                style: TextStyle(fontSize: 14),
              ),
              onTap: () {
                Get.back();
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (context) => RepostPanel(
                    rid: videoDetail.aid,
                    dynType: 8,
                    pic: videoDetail.pic,
                    title: videoDetail.title,
                    uname: videoDetail.owner?.name,
                    replyInfo: (
                      oid: videoDetailCtr.aid,
                      replyType: videoDetailCtr.videoType.replyType,
                    ),
                    mentionItem: videoDetail.owner?.mentionItem,
                  ),
                );
              },
            ),
          if (isLogin)
            ListTile(
              dense: true,
              title: const Text(
                '分享至消息',
                style: TextStyle(fontSize: 14),
              ),
              onTap: () {
                Get.back();
                try {
                  PageUtils.pmShare(
                    context,
                    content: {
                      "id": videoDetail.aid!.toString(),
                      "title": videoDetail.title!,
                      "headline": videoDetail.title!,
                      "source": 5,
                      "thumb": videoDetail.pic!,
                      "author": videoDetail.owner!.name!,
                      "author_id": videoDetail.owner!.mid!.toString(),
                    },
                  );
                } catch (e) {
                  SmartDialog.showToast(e.toString());
                }
              },
            ),
        ],
      ),
    );
  }

  // 查询关注状态
  Future<void> queryFollowStatus() async {
    final reqBvid = bvid;
    final videoDetail = this.videoDetail.value;
    final reqMid = videoDetail.owner?.mid;
    if (reqMid == null || videoDetail.staff?.isNotEmpty == true) {
      return;
    }
    final res = await UserHttp.userRelation(reqMid);
    if (isClosed ||
        reqBvid != bvid ||
        reqMid != this.videoDetail.value.owner?.mid) {
      return;
    }
    if (res case Success(:final response)) {
      if (response.special == 1) response.attribute = -10;
      followStatus.value = response;
    }
  }

  // 关注/取关up
  Future<void> actionRelationMod(BuildContext context) async {
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    final videoDetail = this.videoDetail.value;
    if (videoDetail.staff?.isNotEmpty == true) {
      return;
    }
    int? mid = videoDetail.owner?.mid;
    if (mid == null) {
      return;
    }
    int attr = followStatus.value.attribute ?? 0;
    if (attr == 128) {
      final res = await VideoHttp.relationMod(
        mid: mid,
        act: 6,
        reSrc: 11,
      );
      if (isClosed) return;
      if (res.isSuccess) {
        followStatus
          ..value.attribute = 0
          ..refresh();
      }
      return;
    } else {
      RequestUtils.actionRelationMod(
        context: context,
        mid: mid,
        isFollow: attr != 0,
        followStatus: followStatus.value,
        afterMod: (attribute) {
          if (isClosed) return;
          followStatus
            ..value.attribute = attribute
            ..refresh();
          _followStatusTimer?.cancel();
          _followStatusTimer = Timer(const Duration(milliseconds: 500), () {
            if (!isClosed) queryFollowStatus();
          });
        },
      );
    }
  }

  int _episodeChangeSeq = 0;

  // 修改分P或番剧分集
  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    bool isStein = false,
  }) async {
    final reqSeq = ++_episodeChangeSeq;
    try {
      final String bvid = episode.bvid ?? this.bvid;
      final int aid = episode.aid ?? IdUtils.bv2av(bvid);
      int? cid = episode.cid;
      Dimension? dimension;
      if (cid == null) {
        if (await SearchHttp.ab2cWithDimension(aid: aid, bvid: bvid)
            case final res?) {
          cid = res.cid;
          dimension = res.dimension;
        }
        if (isClosed || reqSeq != _episodeChangeSeq) return false;
      }
      if (cid == null) {
        return false;
      }

      final String? cover = episode.cover;

      // 重新获取视频资源
      if (videoDetailCtr.isPlayAll) {
        if (videoDetailCtr.mediaList.indexWhere((item) => item.bvid == bvid) ==
            -1) {
          if (dimension == null && episode is EpisodeItem) {
            dimension = episode.page?.dimension;
          }
          PageUtils.toVideoPage(
            bvid: bvid,
            cid: cid,
            cover: cover,
            dimension: dimension,
            title: episode.title,
          );
          return false;
        }
      }

      final lastBvid = videoDetailCtr.bvid;

      videoDetailCtr
        ..plPlayerController.pause(isInterrupt: true)
        ..makeHeartBeat()
        ..updateMediaListHistory(aid)
        ..onReset(isStein: isStein)
        ..bvid = bvid
        ..aid = aid
        ..cid.value = cid
        ..queryVideoUrl();

      if (lastBvid != bvid) {
        reload = true;
        aiConclusionResult = null;

        if (cover != null && cover.isNotEmpty) {
          videoDetailCtr.cover.value = cover;
        }

        // 重新请求相关视频
        if (videoDetailCtr.plPlayerController.showRelatedVideo) {
          try {
            Get.find<RelatedController>(tag: heroTag)
              ..bvid = bvid
              ..queryData();
          } catch (_) {}
        }

        // 重新请求评论
        if (videoDetailCtr.showReply) {
          try {
            final replyCtr = Get.find<VideoReplyController>(tag: heroTag);
            if (replyCtr.loadingState.value is! Loading) {
              replyCtr.onReload();
            }
          } catch (_) {}
        }

        hasLater.value = videoDetailCtr.sourceType == SourceType.watchLater;
        queryVideoIntro();
      } else {
        updateIndex();
        if (episode is Part) {
          final videoDetail = this.videoDetail.value;
          notifyVideoDetailChange(
            episode,
            cid,
            heroTag,
            artist: videoDetail.owner?.name,
            cover: videoDetail.pic,
          );
        }
      }

      queryOnlineTotal();
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('ugc onChangeEpisode: $e');
      return false;
    }
  }

  /// 播放上一个
  @override
  bool prevPlay({bool skipPart = false}) {
    final List<BaseEpisodeItem> episodes = <BaseEpisodeItem>[];
    bool isPart = false;
    final videoDetail = this.videoDetail.value;
    if (!skipPart && videoDetail.hasParts) {
      isPart = true;
      episodes.addAll(videoDetail.pages!);
    } else if (videoDetailCtr.isPlayAll) {
      episodes.addAll(videoDetailCtr.mediaList);
    } else if (videoDetail.hasSeason) {
      for (final section in videoDetail.ugcSeason!.sections ?? const []) {
        episodes.addAll(section.episodes ?? const []);
      }
    }

    if (episodes.isEmpty) {
      return false;
    }

    final targetCid = skipPart ? seasonCid : this.cid.rawValue;
    final currIndex = episodes.indexWhere((e) => e.cid == targetCid);
    if (currIndex == -1) return false;

    int prevIndex = currIndex - 1;
    final playRepeat = videoDetailCtr.plPlayerController.playRepeat;

    // 列表循环
    if (prevIndex < 0) {
      if (isPart && (videoDetailCtr.isPlayAll || videoDetail.hasSeason)) {
        return prevPlay(skipPart: true);
      }
      if (playRepeat == PlayRepeat.listCycle) {
        prevIndex = episodes.length - 1;
      } else {
        return false;
      }
    }

    int? cid = episodes[prevIndex].cid;
    while (cid == null) {
      prevIndex--;
      if (prevIndex < 0) {
        return false;
      }
      cid = episodes[prevIndex].cid;
    }

    if (cid != this.cid.value) {
      onChangeEpisode(episodes[prevIndex]);
      return true;
    } else if (playRepeat == PlayRepeat.listCycle) {
      videoDetailCtr.plPlayerController.play(repeat: true);
      return true;
    } else {
      return false;
    }
  }

  /// 列表循环或者顺序播放时，自动播放下一个
  @override
  bool nextPlay({bool skipPart = false}) {
    try {
      final List<BaseEpisodeItem> episodes = <BaseEpisodeItem>[];
      bool isPart = false;
      final videoDetail = this.videoDetail.value;

      // part -> playall -> season
      if (!skipPart && videoDetail.hasParts) {
        isPart = true;
        final List<Part> pages = videoDetail.pages!;
        episodes.addAll(pages);
      } else if (videoDetailCtr.isPlayAll) {
        episodes.addAll(videoDetailCtr.mediaList);
      } else if (videoDetail.ugcSeason != null) {
        for (final section in videoDetail.ugcSeason!.sections ?? const []) {
          episodes.addAll(section.episodes ?? const []);
        }
      }

      final PlayRepeat playRepeat =
          videoDetailCtr.plPlayerController.playRepeat;

      if (episodes.isEmpty) {
        if (playRepeat == PlayRepeat.listCycle) {
          videoDetailCtr.plPlayerController.play(repeat: true);
          return true;
        }
        if (playRepeat == PlayRepeat.autoPlayRelated &&
            videoDetailCtr.plPlayerController.showRelatedVideo) {
          return playRelated();
        }
        return false;
      }

      final targetCid = skipPart ? seasonCid : this.cid.rawValue;
      final currIndex = episodes.indexWhere((e) => e.cid == targetCid);
      if (currIndex == -1) return false;

      int nextIndex = currIndex + 1;

      if (!isPart &&
          videoDetailCtr.isPlayAll &&
          currIndex == episodes.length - 2) {
        videoDetailCtr.getMediaList();
      }

      // 列表循环
      if (nextIndex >= episodes.length) {
        if (isPart &&
            (videoDetailCtr.isPlayAll || videoDetail.ugcSeason != null)) {
          return nextPlay(skipPart: true);
        }

        if (playRepeat == PlayRepeat.listCycle) {
          nextIndex = 0;
        } else if (playRepeat == PlayRepeat.autoPlayRelated &&
            videoDetailCtr.plPlayerController.showRelatedVideo) {
          return playRelated();
        } else {
          return false;
        }
      }

      int? cid = episodes[nextIndex].cid;
      while (cid == null) {
        nextIndex++;
        if (nextIndex >= episodes.length) {
          return false;
        }
        cid = episodes[nextIndex].cid;
      }

      if (cid != this.cid.value) {
        onChangeEpisode(episodes[nextIndex]);
        return true;
      } else if (playRepeat == PlayRepeat.listCycle) {
        videoDetailCtr.plPlayerController.play(repeat: true);
        return true;
      } else {
        return false;
      }
    } catch (_) {
      return false;
    }
  }

  bool playRelated() {
    if (isClosed) return false;
    RelatedController relatedCtr;
    if (Get.isRegistered<RelatedController>(tag: heroTag)) {
      relatedCtr = Get.find<RelatedController>(tag: heroTag);
    } else {
      final reqBvid = bvid;
      final reqCid = cid.value;
      final wasCompleted =
          videoDetailCtr.plPlayerController.playerStatus.isCompleted;
      relatedCtr = Get.put(RelatedController(autoQuery: false), tag: heroTag)
        ..queryData().whenComplete(() {
          final plPlayerCtr = videoDetailCtr.plPlayerController;
          if (!isClosed &&
              bvid == reqBvid &&
              cid.value == reqCid &&
              plPlayerCtr.bvid == reqBvid &&
              (!wasCompleted || plPlayerCtr.playerStatus.isCompleted)) {
            if (!playRelated() &&
                wasCompleted &&
                plPlayerCtr.playerStatus.isCompleted &&
                !plPlayerCtr.isPipMode) {
              if (plPlayerCtr.autoExitFullscreen) {
                plPlayerCtr.triggerFullScreen(status: false);
              }
              if (plPlayerCtr.controlsLock.value) {
                plPlayerCtr.onLockControl(false);
              }
            }
          }
        });
      return true;
    }

    if (relatedCtr.loadingState.value case Success(:final response)) {
      final firstItem = response?.firstOrNull;
      if (firstItem == null) {
        SmartDialog.showToast('暂无相关视频，停止连播');
        return false;
      }
      onChangeEpisode(
        BaseEpisodeItem(
          aid: firstItem.aid,
          bvid: firstItem.bvid,
          cid: firstItem.cid,
          cover: firstItem.cover,
        ),
      );
      return true;
    }

    return false;
  }

  // ai总结
  static Future<AiConclusionResult?> getAiConclusion(
    String bvid,
    int cid,
    int? mid,
  ) async {
    if (!Accounts.heartbeat.isLogin) {
      SmartDialog.showToast("账号未登录");
      return null;
    }
    SmartDialog.showLoading(msg: '正在获取AI总结');
    try {
      final res = await VideoHttp.aiConclusion(
        bvid: bvid,
        cid: cid,
        upMid: mid,
      );
      if (res case Success(:final response)) {
        return response.modelResult;
      } else if (res is Error && res.code == 1) {
        SmartDialog.showToast("AI处理中，请稍后再试");
      } else {
        SmartDialog.showToast("当前视频暂不支持AI视频总结");
      }
      return null;
    } finally {
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
  }

  Future<void> aiConclusion() async {
    final reqBvid = bvid;
    final reqCid = cid.value;
    final res = await getAiConclusion(
      reqBvid,
      reqCid,
      videoDetail.value.owner?.mid,
    );
    if (isClosed || reqBvid != bvid || reqCid != cid.value) return;
    aiConclusionResult = res;
  }

  @override
  void onClose() {
    _followStatusTimer?.cancel();
    _followStatusTimer = null;
    indexNotifier.dispose();
    super.onClose();
  }
}
