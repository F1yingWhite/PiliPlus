import 'dart:math' as math;

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart'
    show BiliDownloadEntryInfo;
import 'package:PiliPlus/pages/audio/base_controller.dart';
import 'package:PiliPlus/pages/download/download/controller.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:get/get.dart';

class OfflineAudioController extends GetxController
    with
        GetSingleTickerProviderStateMixin,
        BlockConfigMixin,
        BlockMixin,
        BaseAudioController<BiliDownloadEntryInfo> {
  @override
  bool get isUgc => true;

  @override
  bool get isFileSource => true;

  @override
  int? get timeLength {
    final duration = player?.state.duration;
    if (duration != null && duration > Duration.zero) {
      return duration.inMilliseconds;
    }
    return audioItem.value?.totalTimeMilli;
  }

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    final rawPlaylist = args['playlist'];
    final List<BiliDownloadEntryInfo>? source =
        rawPlaylist is List<BiliDownloadEntryInfo>
        ? rawPlaylist
        : rawPlaylist is List
        ? rawPlaylist.whereType<BiliDownloadEntryInfo>().toList()
        : (Get.isRegistered<DownloadController>()
              ? Get.find<DownloadController>().episodes
              : null);
    playlist = source != null
        ? List<BiliDownloadEntryInfo>.of(source)
        : <BiliDownloadEntryInfo>[];
    if (playlist != null && playlist!.isNotEmpty) {
      final int index;
      if (safeToInt(args['index']) case final int i) {
        index = i.clamp(0, playlist!.length - 1);
      } else if (safeToInt(args['cid']) case final int cid) {
        index = math.max(0, playlist!.indexWhere((e) => e.cid == cid));
      } else {
        index = 0;
      }
      playIndex(index);
    }
  }

  @override
  void updateCurrItem(BiliDownloadEntryInfo item) {
    super.updateCurrItem(item);
    notifyVideoDetailChange(
      item,
      item.cid,
      hashCode.toString(),
    );
  }

  @override
  bool playNext() {
    if (index != null && playlist != null && player != null) {
      final next = index! + 1;
      if (next >= 0 && next < playlist!.length) {
        cancelPendingErrorRecovery();
        playIndex(next);
        return true;
      }
    }
    return false;
  }

  @override
  bool playPrev() {
    if (index != null && playlist != null && player != null) {
      final prev = index! - 1;
      if (prev >= 0 && prev < playlist!.length) {
        cancelPendingErrorRecovery();
        playIndex(prev);
        return true;
      }
    }
    return false;
  }

  @override
  Future<bool> onPlaybackError(String error) async => false;

  @override
  void playIndex(int index) {
    if (playlist == null || index < 0 || index >= playlist!.length) return;
    if (index == this.index) return;
    cancelPendingErrorRecovery(clearStart: this.index != null);
    final entry = playlist![index];
    final fileSource = FileSource.fromEntry(entry);
    final mediaPath = fileSource.audioSource ?? fileSource.videoSource;
    if (mediaPath.isEmpty) return;
    this.index = index;
    updateCurrItem(entry);
    onOpenMedia(mediaPath).whenComplete(() {
      if (!isClosed && this.index == index && audioItem.rawValue == entry) {
        _initLocalSkipIfNeeded(entry);
      }
    });
  }

  void _initLocalSkipIfNeeded(BiliDownloadEntryInfo entry) {
    if (enableBlock) {
      resetBlock();
      if (entry.segments case final list? when list.isNotEmpty) {
        handleSBData(list);
      }
    }
  }
}
