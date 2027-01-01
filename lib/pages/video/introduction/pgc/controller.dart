import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/pgc.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/pgc_episode_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart'
    hide EpisodeItem;
import 'package:PiliPlus/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/dynamics_repost/view.dart';
import 'package:PiliPlus/pages/video/reply/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

typedef OnChangePgcEpisode = Function(
  BaseEpisodeItem episode, {
  PgcEpisodeType? episodeType,
});

class PgcIntroController extends CommonIntroController {
  late int seasonId;
  late int epId;

  late final String pgcType = pgcItem.type == 1 || pgcItem.type == 4
      ? '追番'
      : '追剧';

  late final bool isPgc;
  late PgcInfoModel pgcItem;
  late PgcEpisodeType episodeType;

  @override
  bool get hasEpisodes => episodes.length > 1;

  ScrollController? seasonController;

  @override
  (Object, int) get getFavRidType => (epId, 24);

  @override
  StatDetail? getStat() => pgcItem.stat;

  late final RxBool isFollowed = false.obs;
  late final RxInt followStatus = (-1).obs;
  late final RxBool isFav = (pgcItem.userStatus?.favored == 1).obs;

  late int seasonIndex = 0;
  late int episodeIndex = 0;
  late int sectionIndex = 0;
  late int pvIndex = 0;

  late final _replyCtr = Get.find<VideoReplyController>(tag: heroTag);

  @override
  void onInit() {
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    seasonId = args['seasonId'] is int ? args['seasonId'] as int : 0;
    epId = args['epId'] is int ? args['epId'] as int : 0;
    isPgc = args['videoType'] == VideoType.pgc;
    if (args['sectionIndex'] case final int value) {
      episodeType = .section;
      sectionIndex = value;
    } else {
      episodeType = .episode;
    }
    final rawPgcItem = args['pgcItem'];
    if (rawPgcItem is! PgcInfoModel) {
      pgcItem = PgcInfoModel();
      super.onInit();
      return;
    }
    pgcItem = rawPgcItem;

    super.onInit();

    seasonIndex = math.max(
      0,
      pgcItem.seasons?.indexWhere((e) => e.seasonId == seasonId) ?? 0,
    );
    _updateEpisodeIndex(cid.value);

    _onGetPgcInfo();
  }

  void _onGetPgcInfo() {
    if (isPgc) {
      if (isLogin) {
        queryIsFollowed();
        queryPgcLikeCoinFav();
      }
      queryVideoTags();
    }
  }

  // 获取点赞/投币/收藏状态
  Future<void> queryPgcLikeCoinFav() async {
    final reqEpId = epId;
    final result = await VideoHttp.pgcLikeCoinFav(epId: reqEpId);
    if (isClosed || reqEpId != epId) return;
    if (result case Success(:final response)) {
      final hasLike = response.like == 1;
      final hasFav = response.favorite == 1;
      late final stat = pgcItem.stat;
      if (hasLike) {
        stat?.like = math.max(1, stat.like);
      }
      if (hasFav) {
        stat?.favorite = math.max(1, stat.favorite);
      }
      this.hasLike.value = hasLike;
      coinNum.value = response.coinNumber ?? 0;
      this.hasFav.value = hasFav;
    }
  }

  bool _isLiking = false;
  bool _isTripling = false;

  // （取消）点赞
  @override
  Future<void> actionLikeVideo() async {
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    if (_isLiking) return;
    _isLiking = true;
    final reqBvid = bvid;
    final reqEpId = epId;
    final reqSeasonId = seasonId;
    final newVal = !hasLike.value;
    try {
      final result = await VideoHttp.likeVideo(bvid: reqBvid, type: newVal);
      if (isClosed ||
          reqBvid != bvid ||
          reqEpId != epId ||
          reqSeasonId != seasonId) {
        return;
      }
      if (result case Success(:final response)) {
        SmartDialog.showToast(newVal ? response : '取消赞');
        pgcItem.stat?.like += newVal ? 1 : -1;
        hasLike.value = newVal;
      } else {
        result.toast();
      }
    } finally {
      _isLiking = false;
    }
  }

  @override
  int get copyright => 1;

  // 分享视频
  @override
  void actionShareVideo(BuildContext context) {
    final videoUrl = '${HttpString.baseUrl}/bangumi/play/ep$epId';
    final playedTimePos = videoDetailCtr.playedTimePos(false);
    final urlWithTime = '$videoUrl$playedTimePos';
    showDialog(
      context: context,
      builder: (_) => SimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          buildCopyLinkTile(videoUrl, playedTimePos),
          DialogOption(
            child: const Text('其它app打开', style: TextStyle(fontSize: 14)),
            onPressed: () {
              Get.back();
              PiliAndroidHelper.openUrl(urlWithTime);
            },
          ),
          if (PlatformUtils.isMobile)
            DialogOption(
              child: const Text('分享视频', style: TextStyle(fontSize: 14)),
              onPressed: () {
                final item = findEpisodeOrNull(cid.value);
                Get.back();
                final epTitle = item?.showTitle ?? '';
                ShareUtils.shareText(
                  '${pgcItem.title ?? ''}${epTitle.isNotEmpty ? ' $epTitle' : ''}'
                  ' - $urlWithTime',
                );
              },
            ),
          if (isLogin)
            DialogOption(
              child: const Text('分享至动态', style: TextStyle(fontSize: 14)),
              onPressed: () {
                Get.back();
                final item = findEpisodeOrNull(cid.value);
                final epTitle = item?.showTitle ?? '';
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (context) => RepostPanel(
                    rid: epId,
                    /*
                    1：番剧 // 4097
                    2：电影 // 4098
                    3：纪录片 // 4101
                    4：国创 // 4100
                    5：电视剧 // 4099
                    6：漫画
                    7：综艺 // 4099
                  */
                    dynType: switch (pgcItem.type) {
                      1 => 4097,
                      2 => 4098,
                      3 => 4101,
                      4 => 4100,
                      5 || 7 => 4099,
                      _ => -1,
                    },
                    pic: pgcItem.cover,
                    title: epTitle.isNotEmpty
                        ? '${pgcItem.title ?? ''}\n$epTitle'
                        : (pgcItem.title ?? ''),
                    uname: '',
                    replyInfo: (
                      oid: videoDetailCtr.aid,
                      replyType: videoDetailCtr.videoType.replyType,
                    ),
                  ),
                );
              },
            ),
          if (isLogin)
            DialogOption(
              child: const Text(
                '分享至消息',
                style: TextStyle(fontSize: 14),
              ),
              onPressed: () {
                Get.back();
                try {
                  final item = findEpisodeOrNull(cid.value);
                  final epTitle = item?.showTitle ?? item?.longTitle ?? '';
                  final title =
                      item?.shareCopy ??
                      '${pgcItem.title ?? ''}${epTitle.isNotEmpty ? ' $epTitle' : ''}';
                  PageUtils.pmShare(
                    context,
                    content: {
                      "id": epId.toString(),
                      "title": title,
                      "url": item?.shareUrl ?? videoUrl,
                      "headline": title,
                      "source": 16,
                      "thumb": item?.cover ?? pgcItem.cover,
                      "source_desc": BiliUtils.pgcType2Label(pgcItem.type),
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

  void _updateEpisodeIndex(int cid) {
    final index = math.max(0, episodes.indexWhere((e) => e.cid == cid));
    if (episodeType == .episode) {
      episodeIndex = index;
      pvIndex = -1;
    } else {
      episodeIndex = -1;
      pvIndex = index;
    }
  }

  int _episodeChangeSeq = 0;

  // 修改分P或番剧分集
  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    PgcEpisodeType? episodeType,
  }) async {
    final reqSeq = ++_episodeChangeSeq;
    try {
      final int? epId = episode.epId ?? episode.id;
      if (epId == null) {
        return false;
      }
      final String bvid = episode.bvid ?? this.bvid;
      final int aid = episode.aid ?? IdUtils.bv2av(bvid);
      final int? cid =
          episode.cid ?? await SearchHttp.ab2c(aid: aid, bvid: bvid);
      if (isClosed || reqSeq != _episodeChangeSeq || cid == null) {
        return false;
      }
      if (episodeType != null) {
        this.episodeType = episodeType;
      }
      final String? cover = episode.cover;

      // 重新获取视频资源
      this.epId = epId;

      _updateEpisodeIndex(cid);

      videoDetailCtr
        ..plPlayerController.pause(isInterrupt: true)
        ..makeHeartBeat()
        ..onReset()
        ..epId = epId
        ..seasonId = seasonId
        ..pgcType = pgcItem.type
        ..bvid = bvid
        ..aid = aid
        ..cid.value = cid
        ..queryVideoUrl();
      if (cover != null && cover.isNotEmpty) {
        videoDetailCtr.cover.value = cover;
      }

      // 重新请求评论
      if (videoDetailCtr.showReply) {
        try {
          if (_replyCtr.loadingState.value is! Loading) {
            _replyCtr.onReload();
          }
        } catch (_) {}
      }

      if (isPgc && isLogin) {
        queryPgcLikeCoinFav();
      }

      hasLater.value = videoDetailCtr.sourceType == SourceType.watchLater;
      queryOnlineTotal();
      if (episode is EpisodeItem) {
        queryVideoIntro(episode);
      } else {
        queryVideoIntro();
      }
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('pgc onChangeEpisode: $e');
      return false;
    }
  }

  // 追番
  Future<void> pgcAdd() async {
    final reqSeasonId = seasonId;
    final result = await VideoHttp.pgcAdd(seasonId: pgcItem.seasonId);
    if (isClosed || reqSeasonId != seasonId) return;
    if (result case Success(:final response)) {
      isFollowed.value = true;
      followStatus.value = 2;
      SmartDialog.showToast(response);
    } else {
      result.toast();
    }
  }

  // 取消追番
  Future<void> pgcDel() async {
    final reqSeasonId = seasonId;
    final result = await VideoHttp.pgcDel(seasonId: pgcItem.seasonId);
    if (isClosed || reqSeasonId != seasonId) return;
    if (result case Success(:final response)) {
      isFollowed.value = false;
      SmartDialog.showToast(response);
    } else {
      result.toast();
    }
  }

  Future<void> pgcUpdate(int status) async {
    final reqSeasonId = seasonId;
    final result = await VideoHttp.pgcUpdate(
      seasonId: pgcItem.seasonId.toString(),
      status: status,
    );
    if (isClosed || reqSeasonId != seasonId) return;
    if (result case Success(:final response)) {
      followStatus.value = status;
      SmartDialog.showToast(response);
    } else {
      result.toast();
    }
  }

  @override
  bool prevPlay() {
    final episodes = this.episodes;
    if (episodes.isEmpty) return false;
    final currIndex = episodes.indexWhere(
      (e) => e.cid == videoDetailCtr.cid.value,
    );
    if (currIndex == -1) return false;
    int prevIndex = currIndex - 1;
    final PlayRepeat playRepeat = videoDetailCtr.plPlayerController.playRepeat;
    if (prevIndex < 0) {
      if (playRepeat == PlayRepeat.listCycle) {
        prevIndex = episodes.length - 1;
      } else {
        return false;
      }
    }
    final target = episodes[prevIndex];
    if (target.cid != videoDetailCtr.cid.value) {
      onChangeEpisode(target);
      return true;
    } else if (playRepeat == PlayRepeat.listCycle) {
      videoDetailCtr.plPlayerController.play(repeat: true);
      return true;
    }
    return false;
  }

  /// 列表循环或者顺序播放时，自动播放下一个；自动连播时，播放相关视频
  @override
  bool nextPlay() {
    try {
      final episodes = this.episodes;
      if (episodes.isEmpty) return false;

      final PlayRepeat playRepeat =
          videoDetailCtr.plPlayerController.playRepeat;

      final currIndex = episodes.indexWhere(
        (e) => e.cid == videoDetailCtr.cid.value,
      );
      if (currIndex == -1) return false;
      int nextIndex = currIndex + 1;
      // 列表循环
      if (nextIndex >= episodes.length) {
        if (playRepeat == PlayRepeat.listCycle) {
          nextIndex = 0;
        } else {
          return false;
        }
      }
      final target = episodes[nextIndex];
      if (target.cid != videoDetailCtr.cid.value) {
        onChangeEpisode(target);
        return true;
      } else if (playRepeat == PlayRepeat.listCycle) {
        videoDetailCtr.plPlayerController.play(repeat: true);
        return true;
      }
      return false;
    } catch (_) {
      return false;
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
    final reqEpId = epId;
    final reqSeasonId = seasonId;
    final maxCoins = isHasCopyright(copyright) ? 2 : 1;
    final delta = (maxCoins - coinNum.value).clamp(0, maxCoins).toInt();
    try {
      final result = await VideoHttp.pgcTriple(
        epId: reqEpId,
        seasonId: reqSeasonId,
      );
      if (result case Success(:final response)) {
        if (response.coin == 1 && delta > 0) {
          GlobalData().afterCoin(delta);
        }
        if (isClosed ||
            reqBvid != bvid ||
            reqEpId != epId ||
            reqSeasonId != seasonId) {
          return;
        }
        late final stat = pgcItem.stat;
        if (response.like == 1 && !hasLike.value) {
          stat?.like++;
          hasLike.value = true;
        }
        if (response.coin == 1 && delta > 0) {
          stat?.coin += delta;
          coinNum.value += delta;
        }
        if (response.favorite == 1 && !hasFav.value) {
          stat?.favorite++;
          hasFav.value = true;
        }
        if (!hasCoin) {
          SmartDialog.showToast('投币失败');
        } else {
          SmartDialog.showToast('三连成功');
        }
      } else if (!isClosed &&
          reqBvid == bvid &&
          reqEpId == epId &&
          reqSeasonId == seasonId) {
        result.toast();
      }
    } finally {
      _isTripling = false;
    }
  }

  Future<void> queryIsFollowed() async {
    // try {
    //   final result = await Request().get(
    //     'https://www.bilibili.com/bangumi/play/ss$seasonId',
    //   );
    //   dom.Document document = html_parser.parse(result.data);
    //   dom.Element? scriptElement =
    //       document.querySelector('script#__NEXT_DATA__');
    //   if (scriptElement != null) {
    //     dynamic scriptContent = jsonDecode(scriptElement.text);
    //     isFollowed.value =
    //         scriptContent['props']['pageProps']['followState']['isFollowed'];
    //     followStatus.value =
    //         scriptContent['props']['pageProps']['followState']['followStatus'];
    //   }
    // } catch (_) {}

    // ViewGrpc.view(bvid: bvid).then((res) {
    //   if (res.isSuccess) {
    //     ViewPgcAny view = ViewPgcAny.fromBuffer(res.data.supplement.value);
    //     final userStatus = view.ogvData.userStatus;
    //     isFollowed.value = userStatus.follow == 1;
    //     followStatus.value = userStatus.followStatus;
    //   }
    // });

    final reqSeasonId = seasonId;
    final res = await PgcHttp.seasonStatus(reqSeasonId);
    if (isClosed || reqSeasonId != seasonId) return;
    if (res case Success(:final response)) {
      isFollowed.value = response['follow'] == 1;
      followStatus.value = (response['follow_status'] as num?)?.toInt() ?? -1;
    }
  }

  List<EpisodeItem> get episodes {
    if (episodeType == .section) {
      final sections = pgcItem.sections;
      if (sections != null &&
          sectionIndex >= 0 &&
          sectionIndex < sections.length) {
        return sections[sectionIndex].episodes ?? const [];
      }
      return const [];
    }
    return pgcItem.episodes ?? const [];
  }

  EpisodeItem? findEpisodeOrNull(int cid) {
    final list = episodes;
    for (final e in list) {
      if (e.cid == cid) return e;
    }
    return list.firstOrNull;
  }

  EpisodeItem findEpisode(int cid) {
    final episode = findEpisodeOrNull(cid);
    if (episode == null) {
      throw StateError('No episode found for cid $cid');
    }
    return episode;
  }

  @override
  void queryVideoIntro([EpisodeItem? episode]) {
    episode ??= findEpisodeOrNull(cid.value);
    if (episode == null) return;
    videoDetail
      ..value.title = episode.showTitle
      ..refresh();
    notifyVideoDetailChange(
      episode,
      cid.value,
      heroTag,
      artist: pgcItem.title,
    );
  }

  Future<void> onFavPugv(bool isFav) async {
    final reqSeasonId = seasonId;
    final res = isFav
        ? await FavHttp.delFavPugv(reqSeasonId)
        : await FavHttp.addFavPugv(reqSeasonId);
    if (isClosed || reqSeasonId != seasonId) return;
    if (res.isSuccess) {
      this.isFav.toggle();
      SmartDialog.showToast('${isFav ? '取消' : ''}收藏成功');
    } else {
      res.toast();
    }
  }

  bool _changingSeason = false;
  bool get changingSeason => _changingSeason;

  Future<bool> changeSeason(int seasonId, int seasonIndex) async {
    if (_changingSeason) return false;
    _changingSeason = true;
    SmartDialog.showLoading();
    try {
      final res = await SearchHttp.pgcInfo(seasonId: seasonId);
      if (isClosed) return false;
      if (res case Success(:final response)) {
        final (EpisodeItem? episode, int? sectionIndex) = response
            .findEpisode();
        if (episode != null) {
          pgcItem = response;
          this.seasonId = seasonId;
          this.seasonIndex = seasonIndex;
          this.sectionIndex = sectionIndex ?? 0;
          onChangeEpisode(
            episode,
            episodeType: sectionIndex != null ? .section : .episode,
          );
          _onGetPgcInfo();
          return true;
        } else {
          SmartDialog.showToast('剧集为空');
        }
      } else {
        res.toast();
      }
    } catch (_) {
    } finally {
      SmartDialog.dismiss(status: SmartStatus.loading);
      _changingSeason = false;
    }
    return false;
  }

  @override
  void onClose() {
    seasonController?.dispose();
    seasonController = null;
    super.onClose();
  }
}
