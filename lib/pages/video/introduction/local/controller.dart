import 'dart:async' show unawaited;

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/download/download/controller.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/scroll_offset_helper.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:collection/collection.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart'
    show ExtendedNestedScrollController;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:get/get.dart';

class LocalIntroController extends CommonIntroController {
  @override
  void queryVideoIntro() {}

  @override
  int get copyright => throw UnimplementedError();

  @override
  void actionLikeVideo() {}

  @override
  void actionShareVideo(context) {}

  @override
  void actionTriple() {}

  @override
  Future<void> actionFavVideo({bool isQuick = false}) async {}

  @override
  (Object, int) get getFavRidType => throw UnimplementedError();

  @override
  StatDetail? getStat() => null;

  @override
  bool get isShowOnlineTotal => false;

  @override
  void onChangeEpisode(BaseEpisodeItem episode) => throw UnimplementedError();

  @override
  bool get hasEpisodes => list.length > 1;

  @override
  void onInit() {
    super.onInit();
    unawaited(GStorage.ensureWatchProgressBox());
    videoDetail.value.title = videoDetailCtr.args['title'];
    final episodes = Get.isRegistered<DownloadController>()
        ? Get.find<DownloadController>().episodes
        : [videoDetailCtr.entry];
    list = RxList<BiliDownloadEntryInfo>(episodes);
    final currCid = videoDetailCtr.cid.value;
    var index = list.indexWhere((e) => e.cid == currCid);
    if (index < 0) {
      final entry = videoDetailCtr.entry;
      final existingIdx = list.indexOf(entry);
      if (existingIdx >= 0) {
        index = existingIdx;
      } else {
        list.add(entry);
        index = list.length - 1;
      }
    }
    this.index.value = index;
    if (PlatformUtils.isMobile) {
      onVideoDetailChange(list[index]);
    }
    if (index > 0) {
      SchedulerBinding.instance.addPostFrameCallback(jumpToCurr);
    }
  }

  final index = (-1).obs;
  late final RxList<BiliDownloadEntryInfo> list;

  @override
  bool nextPlay({bool manual = true}) {
    final next = index.value + 1;
    if (next < list.length) {
      playIndex(next);
      return true;
    } else {
      final playCtr = videoDetailCtr.plPlayerController;
      if (playCtr.playRepeat == .listCycle) {
        if (list.length == 1) {
          if (playCtr.videoPlayerController case final ctr?) {
            ctr.seek(Duration.zero).whenComplete(() {
              if (!isClosed && !ctr.disposed) ctr.play();
            });
          }
        } else {
          playIndex(0);
        }
        return true;
      }
    }
    return false;
  }

  @override
  bool prevPlay() {
    final prev = index.value - 1;
    if (prev >= 0) {
      playIndex(prev);
      return true;
    }
    return false;
  }

  void playIndex(
    int index, {
    BiliDownloadEntryInfo? entry,
    bool autoPlay = true,
  }) {
    entry ??= list[index];
    if (autoPlay) {
      videoDetailCtr.autoPlay = true;
    }
    videoDetailCtr
      ..onReset()
      ..cover.value = entry.cover
      ..aid = entry.avid
      ..bvid = entry.bvid
      ..cid.value = entry.cid
      ..initFileSource(entry)
      ..initPlayerIfNeeded(false);
    videoDetail
      ..value.title = entry.showTitle
      ..refresh();
    this.index.value = index;
    if (PlatformUtils.isMobile) {
      onVideoDetailChange(entry);
    }
  }

  void onVideoDetailChange(BiliDownloadEntryInfo entry) {
    notifyVideoDetailChange(entry, entry.cid, heroTag);
  }

  void jumpToCurr([_]) {
    if (isClosed) return;
    final (double offset, double remain) = calcFixedItemOffset(
      index: index.rawValue,
      itemCount: list.length,
    );
    try {
      final introScrollCtr = videoDetailCtr.introScrollCtr;
      if (introScrollCtr != null && introScrollCtr.hasClients) {
        final position = introScrollCtr.positions.last;
        final adjustOffset = adjustScrollOffset(
          offset: offset,
          remain: remain,
          viewportDimension: position.viewportDimension,
        );
        position.jumpTo(adjustOffset);
      } else {
        final state = videoDetailCtr.nestedKey.currentState;
        if (state != null && state.mounted) {
          final position =
              (state.innerController as ExtendedNestedScrollController)
                  .nestedPositions
                  .firstOrNull;
          if (position == null) return;
          final adjustOffset = adjustScrollOffset(
            offset: offset,
            remain: remain,
            viewportDimension: position.viewportDimension,
          );
          position.localJumpTo(adjustOffset);
        }
      }
    } catch (_) {}
  }
}
