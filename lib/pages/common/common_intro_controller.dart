import 'dart:async' show FutureOr, StreamSubscription, Timer;

import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliPlus/models_new/video/video_tag/data.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_mixin.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

abstract class CommonIntroController extends GetxController
    with GetSingleTickerProviderStateMixin, TripleMixin, FavMixin {
  late final String heroTag;

  int get aid => videoDetailCtr.aid;
  String get bvid => videoDetailCtr.bvid;
  RxInt get cid => videoDetailCtr.cid;
  late final videoDetailCtr = Get.find<VideoDetailController>(tag: heroTag);

  // 是否稍后再看
  late final RxBool hasLater;

  final Rx<List<VideoTagItem>?> videoTags = Rx<List<VideoTagItem>?>(null);

  bool isProcessing = false;
  Future<void> handleAction(FutureOr Function() action) async {
    if (!isProcessing) {
      isProcessing = true;
      try {
        await action();
      } finally {
        isProcessing = false;
      }
    }
  }

  @override
  late final isLogin = Accounts.main.isLogin;

  StatDetail? getStat();

  @override
  void updateFavCount(int count) {
    getStat()?.favorite += count;
  }

  final Rx<VideoDetailData> videoDetail = VideoDetailData().obs;

  void queryVideoIntro();

  bool get hasEpisodes;

  bool prevPlay();
  bool nextPlay();

  void actionShareVideo(BuildContext context);

  void onChangeEpisode(BaseEpisodeItem episode);

  Widget buildCopyLinkTile(String videoUrl, String playedTimePos) {
    return ListTile(
      dense: true,
      title: const Text(
        '复制链接',
        style: TextStyle(fontSize: 14),
      ),
      onTap: () {
        Get.back();
        Utils.copyText(videoUrl);
      },
      trailing: playedTimePos.isNotEmpty
          ? iconButton(
              tooltip: '精确分享',
              icon: const Icon(Icons.timer_outlined),
              onPressed: () {
                Get.back();
                Utils.copyText('$videoUrl$playedTimePos');
              },
            )
          : null,
    );
  }

  // 同时观看
  final bool isShowOnlineTotal = Pref.enableOnlineTotal;
  late final RxString total = '1'.obs;
  Timer? timer;
  StreamSubscription<bool>? _fullScreenSub;
  bool _wasFullScreen = false;
  DateTime? _lastOnlineTotalAt;
  static const Duration _kOnlineTotalCooldown = Duration(seconds: 10);

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    heroTag = args['heroTag'] is String ? args['heroTag'] as String : '';
    hasLater = RxBool(
      args['viewLater'] is bool
          ? args['viewLater'] as bool
          : args['sourceType'] == SourceType.watchLater,
    );

    queryVideoIntro();
    startTimer();
    if (isShowOnlineTotal) {
      final isFullScreenRx = videoDetailCtr.plPlayerController.isFullScreen;
      _wasFullScreen = isFullScreenRx.rawValue;
      _fullScreenSub = isFullScreenRx.listen((isFullScreen) {
        final wasFullScreen = _wasFullScreen;
        _wasFullScreen = isFullScreen;
        if (wasFullScreen && !isFullScreen && !isClosed && timer != null) {
          final now = DateTime.now();
          if (_lastOnlineTotalAt == null ||
              now.difference(_lastOnlineTotalAt!) >= _kOnlineTotalCooldown) {
            queryOnlineTotal();
          }
        }
      });
    }
  }

  void startTimer() {
    if (isShowOnlineTotal) {
      if (PlPlayerController.instance?.isFullScreen.value != true) {
        queryOnlineTotal();
      }
      timer ??= Timer.periodic(const Duration(seconds: 30), (Timer timer) {
        if (isClosed) {
          cancelTimer();
          return;
        }
        final player = PlPlayerController.instance;
        if (player?.isFullScreen.value == true ||
            player?.playerStatus.isPlaying != true) {
          return;
        }
        queryOnlineTotal();
      });
    }
  }

  void cancelTimer() {
    timer?.cancel();
    timer = null;
  }

  // 查看同时在看人数
  Future<void> queryOnlineTotal() async {
    if (!isShowOnlineTotal || isClosed) {
      return;
    }
    _lastOnlineTotalAt = DateTime.now();
    final reqBvid = bvid;
    final result = await VideoHttp.onlineTotal(
      aid: aid,
      bvid: reqBvid,
      cid: cid.value,
    );
    if (isClosed || bvid != reqBvid) return;
    if (result case Success(:final response)) {
      total.value = response;
    }
  }

  @override
  void onClose() {
    _fullScreenSub?.cancel();
    _fullScreenSub = null;
    cancelTimer();
    super.onClose();
  }

  @override
  Object get favTargetKey => (bvid, getFavRidType);

  bool _isPayingCoin = false;

  @override
  Future<void> onPayCoin(int coin, bool coinWithLike) async {
    if (_isPayingCoin) return;
    final stat = getStat();
    if (stat == null) {
      return;
    }
    _isPayingCoin = true;
    final reqBvid = bvid;
    try {
      final res = await VideoHttp.coinVideo(
        bvid: reqBvid,
        multiply: coin,
        selectLike: coinWithLike ? 1 : 0,
      );
      if (res.isSuccess) {
        GlobalData().afterCoin(coin);
        if (isClosed) return;
        SmartDialog.showToast('投币成功');
        if (bvid != reqBvid) return;
        coinNum.value += coin;
        final currentStat = (getStat() ?? stat)..coin += coin;
        if (coinWithLike && !hasLike.value) {
          currentStat.like++;
          hasLike.value = true;
        }
      } else if (!isClosed) {
        res.toast();
      }
    } finally {
      _isPayingCoin = false;
    }
  }

  Future<void> queryVideoTags() async {
    final reqBvid = bvid;
    final result = await UserHttp.videoTags(bvid: reqBvid, cid: cid.value);
    if (isClosed || bvid != reqBvid) return;
    videoTags.value = result.dataOrNull;
  }

  bool _isViewLaterPending = false;

  Future<void> viewLater() async {
    if (_isViewLaterPending) return;
    _isViewLaterPending = true;
    final reqBvid = bvid;
    final reqAid = aid;
    final wasLater = hasLater.value;
    try {
      final res = await (wasLater
          ? UserHttp.toViewDel(aids: reqAid)
          : UserHttp.toViewLater(bvid: reqBvid));
      if (isClosed || bvid != reqBvid) return;
      if (res.isSuccess) hasLater.value = !wasLater;
    } finally {
      _isViewLaterPending = false;
    }
  }
}

mixin FavMixin on TripleMixin {
  Set? favIds;
  int? quickFavId;
  late final enableQuickFav = Pref.enableQuickFav;
  final Rx<FavFolderData> favFolderData = FavFolderData().obs;
  bool _isFavPending = false;

  (Object, int) get getFavRidType;
  Object get favTargetKey => getFavRidType;

  Future<LoadingState<FavFolderData>> queryVideoInFolder() async {
    favIds = null;
    final reqTarget = favTargetKey;
    final (rid, type) = getFavRidType;
    final res = await FavHttp.videoInFolder(
      mid: Accounts.main.mid,
      rid: rid,
      type: type,
    );
    if (isClosed || favTargetKey != reqTarget) return res;
    if (res case Success(:final response)) {
      favFolderData.value = response;
      favIds = response.list
          ?.where((item) => item.favState == 1)
          .map((item) => item.id)
          .toSet();
    }
    return res;
  }

  int? get favFolderId {
    if (this.quickFavId != null) {
      return this.quickFavId;
    }
    final quickFavId = Pref.quickFavId;
    final list = favFolderData.value.list;
    if (list == null || list.isEmpty) {
      return null;
    }
    if (quickFavId != null) {
      final folderInfo = list.firstWhereOrNull((e) => e.id == quickFavId);
      if (folderInfo != null) {
        return this.quickFavId = quickFavId;
      } else {
        GStorage.setting.delete(SettingBoxKey.quickFavId);
      }
    }
    return this.quickFavId = list.first.id;
  }

  // 收藏
  void showFavBottomSheet(BuildContext context, {bool isLongPress = false}) {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    // 快速收藏 &
    // 点按 收藏至默认文件夹
    // 长按选择文件夹
    if (enableQuickFav) {
      if (!isLongPress) {
        actionFavVideo(isQuick: true);
      } else {
        PageUtils.showFavBottomSheet(context: context, ctr: this);
      }
    } else if (!isLongPress) {
      PageUtils.showFavBottomSheet(context: context, ctr: this);
    }
  }

  void updateFavCount(int count);

  Future<void> actionFavVideo({bool isQuick = false}) async {
    if (_isFavPending) return;
    _isFavPending = true;
    try {
      feedBack();
      final reqTarget = favTargetKey;
      final (rid, type) = getFavRidType;
      // 收藏至默认文件夹
      if (isQuick) {
        SmartDialog.showLoading(msg: '请求中');
        bool hasFav = false;
        LoadingState? result;
        String? errorToast;
        try {
          final res = await queryVideoInFolder();
          if (isClosed || favTargetKey != reqTarget) return;
          if (res.isSuccess) {
            hasFav = this.hasFav.value;
            if (hasFav) {
              result = await FavHttp.unfavAll(rid: rid, type: type);
            } else {
              final folderId = favFolderId;
              if (folderId == null) {
                errorToast = '未找到收藏夹';
              } else {
                result = await FavHttp.favVideo(
                  resources: '$rid:$type',
                  addIds: folderId.toString(),
                );
              }
            }
          } else {
            result = res;
          }
        } finally {
          SmartDialog.dismiss(status: SmartStatus.loading);
        }
        if (isClosed) return;
        if (errorToast != null) {
          SmartDialog.showToast(errorToast);
        } else if (result != null) {
          if (result.isSuccess) {
            if (favTargetKey == reqTarget) {
              updateFavCount(hasFav ? -1 : 1);
              this.hasFav.toggle();
            }
            SmartDialog.showToast('${hasFav ? '取消' : ''}收藏成功');
          } else {
            result.toast();
          }
        }
        return;
      }

      List<int?> addMediaIdsNew = [];
      List<int?> delMediaIdsNew = [];
      final prevFavIdsCount = favIds?.length ?? 0;
      try {
        if (favFolderData.value.list case final list?) {
          for (final i in list) {
            bool isFaved = favIds?.contains(i.id) == true;
            if (i.favState == 1) {
              if (!isFaved) {
                addMediaIdsNew.add(i.id);
              }
            } else {
              if (isFaved) {
                delMediaIdsNew.add(i.id);
              }
            }
          }
        }
      } catch (e) {
        if (kDebugMode) debugPrint(e.toString());
      }
      SmartDialog.showLoading(msg: '请求中');
      final LoadingState result;
      try {
        result = await FavHttp.favVideo(
          resources: '$rid:$type',
          addIds: addMediaIdsNew.join(','),
          delIds: delMediaIdsNew.join(','),
        );
      } finally {
        SmartDialog.dismiss(status: SmartStatus.loading);
      }
      if (isClosed) return;
      if (result.isSuccess) {
        Get.back();
        final newVal =
            addMediaIdsNew.isNotEmpty ||
            prevFavIdsCount != delMediaIdsNew.length;
        if (favTargetKey == reqTarget && hasFav.value != newVal) {
          updateFavCount(newVal ? 1 : -1);
          hasFav.value = newVal;
        }
        SmartDialog.showToast('${newVal ? '' : '取消'}收藏成功');
      } else {
        result.toast();
      }
    } finally {
      _isFavPending = false;
    }
  }
}
