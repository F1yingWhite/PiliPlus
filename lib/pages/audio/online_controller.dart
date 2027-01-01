import 'package:PiliPlus/bili_stream/bili_stream_engine.dart';
import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliPlus/grpc/audio.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pb.dart'
    show
        DetailItem,
        PlayURLResp,
        PlaylistSource,
        PlayInfo,
        ListOrder,
        DashItem,
        ResponseUrl;
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/audio/base_controller.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart'
    show FavMixin;
import 'package:PiliPlus/pages/dynamics_repost/view.dart';
import 'package:PiliPlus/pages/main_reply/view.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_mixin.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/connectivity_utils.dart';
import 'package:PiliPlus/utils/extension/context_ext.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class OnlineAudioController extends GetxController
    with
        GetTickerProviderStateMixin,
        TripleMixin,
        FavMixin,
        BlockConfigMixin,
        BlockMixin,
        BaseAudioController<DetailItem> {
  Int64 id = Int64.ZERO;
  Int64 oid = Int64.ZERO;
  List<Int64> subId = const [];
  int itemType = 1;
  Int64? extraId;
  PlaylistSource? from;
  @override
  bool get isUgc => itemType == 1;

  static final RegExp _httpUrlRe = RegExp(r'''https?://[^\s'"<>()]+''');

  int cacheAudioQa = Pref.defaultAudioQa;
  int _playSeq = 0;
  int _playlistSeq = 0;
  int _prevSeq = 0;
  int _nextSeq = 0;

  @override
  late final isLogin = Accounts.main.isLogin;

  String? _prev;
  String? _next;
  bool _isLoadingPrev = false;
  bool _isLoadingNext = false;
  bool get reachStart => _prev == null;

  ListOrder order = .ORDER_NORMAL;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    final parsedOid = safeToInt(args['oid']) ?? 0;
    itemType = safeToInt(args['itemType']) ?? 1;
    from = args['from'] is PlaylistSource
        ? args['from'] as PlaylistSource
        : null;
    if (parsedOid <= 0 || from == null) {
      return;
    }
    oid = Int64(parsedOid);
    final parsedId = safeToInt(args['id']);
    id = parsedId != null ? Int64(parsedId) : oid;
    final rawSubId = args['subId'];
    final parsedSubId = rawSubId is List
        ? rawSubId.map(safeToInt).nonNulls.map(Int64.new).toList()
        : null;
    subId = parsedSubId != null && parsedSubId.isNotEmpty ? parsedSubId : [oid];
    final parsedExtraId = safeToInt(args['extraId']);
    if (parsedExtraId != null) {
      extraId = Int64(parsedExtraId);
    }

    _queryPlayList(isInit: true);

    final audioUrl = args['audioUrl'] is String
        ? args['audioUrl'] as String
        : null;
    final hasAudioUrl = audioUrl != null;
    if (hasAudioUrl) {
      _querySponsorBlock();
      onOpenMedia(
        audioUrl,
        grpc: args['grpc'] == true,
        extras: _buildOhosBackupExtras(audioUrl),
      );
    }
    ConnectivityUtils.isWiFi.then((isWiFi) {
      if (isClosed) return;
      cacheAudioQa = isWiFi ? Pref.defaultAudioQa : Pref.defaultAudioQaCellular;
      if (!hasAudioUrl && _playSeq == 0) {
        _queryPlayUrl();
      }
    });
  }

  @override
  void updateCurrItem(DetailItem item) {
    super.updateCurrItem(item);
    hasLike.value = item.stat.hasLike_7;
    coinNum.value = item.stat.hasCoin_8 ? 2 : 0;
    hasFav.value = item.stat.hasFav;
    notifyVideoDetailChange(
      item,
      (subId.firstOrNull ?? oid).toInt(),
      hashCode.toString(),
    );
  }

  Future<void> _queryPlayList({
    bool isInit = false,
    bool isLoadPrev = false,
    bool isLoadNext = false,
  }) async {
    if (oid == Int64.ZERO || (isInit && from == null)) return;
    if (isLoadPrev && (_isLoadingPrev || _prev == null)) return;
    if (isLoadNext && (_isLoadingNext || _next == null)) return;

    final int initSeq;
    int? prevSeq;
    int? nextSeq;
    if (isInit) {
      initSeq = ++_playlistSeq;
      _prevSeq++;
      _nextSeq++;
      _isLoadingPrev = false;
      _isLoadingNext = false;
    } else {
      initSeq = _playlistSeq;
      if (isLoadPrev) {
        prevSeq = ++_prevSeq;
        _isLoadingPrev = true;
      } else if (isLoadNext) {
        nextSeq = ++_nextSeq;
        _isLoadingNext = true;
      }
    }

    try {
      final res = await AudioGrpc.audioPlayList(
        id: id,
        oid: isInit ? oid : null,
        subId: isInit ? subId : null,
        itemType: isInit ? itemType : null,
        from: isInit ? from : null,
        next: isLoadPrev
            ? _prev
            : isLoadNext
            ? _next
            : null,
        extraId: extraId,
        order: order,
      );
      if (isClosed || initSeq != _playlistSeq) return;
      if (isLoadPrev && prevSeq != _prevSeq) return;
      if (isLoadNext && nextSeq != _nextSeq) return;
      if (res case Success(:final response)) {
        if (isInit) {
          late final paginationReply = response.paginationReply;
          _prev = response.reachStart ? null : paginationReply.prev;
          _next = response.reachEnd ? null : paginationReply.next;
          final index = response.list.indexWhere((e) => e.item.oid == oid);
          if (index != -1) {
            this.index = index;
            playlist = response.list;
            updateCurrItem(response.list[index]);
            if (response.list.length > 1) {
              updatePlaybackState();
            }
          }
        } else if (isLoadPrev) {
          _prev = response.reachStart ? null : response.paginationReply.prev;
          if (response.list.isNotEmpty && playlist != null) {
            index += response.list.length;
            playlist!.insertAll(0, response.list);
          }
        } else if (isLoadNext) {
          _next = response.reachEnd ? null : response.paginationReply.next;
          if (response.list.isNotEmpty) {
            playlist?.addAll(response.list);
          }
        }
      } else {
        res.toast();
      }
    } finally {
      if (isLoadPrev && prevSeq == _prevSeq) {
        _isLoadingPrev = false;
      } else if (isLoadNext && nextSeq == _nextSeq) {
        _isLoadingNext = false;
      }
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  void _querySponsorBlock() {
    if (isUgc && enableSponsorBlock) {
      try {
        final bvid = IdUtils.av2bv(oid.toInt());
        final cid = subId.first.toInt();
        querySponsorBlock(bvid: bvid, cid: cid);
      } catch (_) {
        resetBlock();
      }
    } else if (enableBlock) {
      resetBlock();
    }
  }

  Map<String, String>? _buildOhosBackupExtras(
    String selectedUrl, [
    Iterable<String>? rawUrls,
  ]) {
    if (!PlatformUtils.isOhos || selectedUrl.isEmpty) return null;
    final backups = BiliStreamEngine.backupUrlsFor(selectedUrl);
    if (backups.isNotEmpty) {
      return {'bili-video-backups': backups.join('\n')};
    }
    if (rawUrls != null) {
      final fallback = <String>[
        for (final url in rawUrls)
          if (url.isNotEmpty && url != selectedUrl) url,
      ];
      if (fallback.isNotEmpty) {
        return {'bili-video-backups': fallback.join('\n')};
      }
    }
    return null;
  }

  (String url, List<String> allUrls)? _extractPlayUrl(PlayURLResp data) {
    final PlayInfo? playInfo = data.playerInfo.values.firstOrNull;
    if (playInfo == null) return null;
    if (playInfo.hasPlayDash()) {
      final audios = playInfo.playDash.audio;
      if (audios.isEmpty) return null;
      final audio = audios.findTargetMedia((e) => e.id, cacheAudioQa);
      final urls = audio.playUrls.toList(growable: false);
      final selected = VideoUtils.getCdnUrl(urls);
      if (selected.isEmpty) return null;
      return (selected, urls);
    } else if (playInfo.hasPlayUrl()) {
      final durls = playInfo.playUrl.durl;
      if (durls.isEmpty) return null;
      final urls = durls.first.playUrls.toList(growable: false);
      final selected = VideoUtils.getCdnUrl(urls);
      if (selected.isEmpty) return null;
      return (selected, urls);
    }
    return null;
  }

  Future<bool> _queryPlayUrl({
    int? seq,
    Int64? targetOid,
    List<Int64>? targetSubId,
    int? targetItemType,
    bool isRecovery = false,
    void Function()? onSuccess,
  }) async {
    final reqOid = targetOid ?? oid;
    if (reqOid == Int64.ZERO) return false;
    final reqSubId = targetSubId ?? subId;
    final reqItemType = targetItemType ?? itemType;
    final playSeq = seq ?? ++_playSeq;
    final res = await AudioGrpc.audioPlayUrl(
      itemType: reqItemType,
      oid: reqOid,
      subId: reqSubId,
    );
    if (isClosed || playSeq != _playSeq) return false;
    if (res case Success(:final response)) {
      final extracted = _extractPlayUrl(response);
      if (extracted == null) return false;
      onSuccess?.call();
      if (!isRecovery) {
        _querySponsorBlock();
      }
      final (selectedUrl, allUrls) = extracted;
      if (!isRecovery) {
        position.value = 0;
      }
      onOpenMedia(
        selectedUrl,
        extras: _buildOhosBackupExtras(selectedUrl, allUrls),
        resetErrorCount: !isRecovery,
      );
      return true;
    } else {
      if (!isRecovery) {
        res.toast();
      }
      return false;
    }
  }

  @override
  Future<bool> onPlaybackError(String error) {
    if (isClosed || oid == Int64.ZERO) return Future.value(false);
    final failedUrl = _httpUrlRe.firstMatch(error)?.group(0) ?? currentUrl;
    if (failedUrl != null && failedUrl.isNotEmpty) {
      CdnAccelerator.instance.recordHostFailure(failedUrl);
    }
    return _queryPlayUrl(isRecovery: true);
  }

  @override
  Future<void> actionLikeVideo() async {
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    final newVal = !hasLike.value;
    final res = await AudioGrpc.audioThumbUp(
      oid: oid,
      subId: subId,
      itemType: itemType,
      type: newVal ? .LIKE : .CANCEL_LIKE,
    );
    if (isClosed) return;
    if (res case Success(:final response)) {
      hasLike.value = newVal;
      try {
        audioItem.value!.stat
          ..hasLike_7 = newVal
          ..like += newVal ? 1 : -1;
        audioItem.refresh();
      } catch (_) {}
      SmartDialog.showToast(response.message);
    } else {
      res.toast();
    }
  }

  @override
  Future<void> actionTriple() async {
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    final res = await AudioGrpc.audioTripleLike(
      oid: oid,
      subId: subId,
      itemType: itemType,
    );
    if (isClosed) return;
    if (res case Success(:final response)) {
      hasLike.value = true;
      if (response.coinOk && !hasCoin) {
        coinNum.value = 2;
        GlobalData().afterCoin(2);
        try {
          audioItem.value!.stat
            ..hasCoin_8 = true
            ..coin += 2;
          audioItem.refresh();
        } catch (_) {}
      }
      hasFav.value = true;
      if (!hasCoin) {
        SmartDialog.showToast('投币失败');
      } else {
        SmartDialog.showToast('三连成功');
      }
    } else {
      res.toast();
    }
  }

  @override
  int get copyright => audioItem.value?.arc.copyright ?? 1;

  @override
  Future<void> onPayCoin(int coin, bool coinWithLike) async {
    final res = await AudioGrpc.audioCoinAdd(
      oid: oid,
      subId: subId,
      itemType: itemType,
      num: coin,
      thumbUp: coinWithLike,
    );
    if (isClosed) return;
    if (res.isSuccess) {
      final updateLike = !hasLike.value && coinWithLike;
      if (updateLike) {
        hasLike.value = true;
      }
      coinNum.value += coin;
      try {
        final stat = audioItem.value!.stat
          ..hasCoin_8 = true
          ..coin += coin;
        if (updateLike) {
          stat
            ..hasLike_7 = true
            ..like += 1;
        }
        audioItem.refresh();
      } catch (_) {}
      GlobalData().afterCoin(coin);
    } else {
      res.toast();
    }
  }

  @override
  void showFavBottomSheet(BuildContext context, {bool isLongPress = false}) {
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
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

  void showReply() {
    MainReplyPage.toMainReplyPage(
      oid: oid.toInt(),
      replyType: isUgc ? 1 : 14,
    );
  }

  String get audioUrl => isUgc
      ? '${HttpString.baseUrl}/video/${IdUtils.av2bv(oid.toInt())}'
      : '${HttpString.baseUrl}/audio/au$oid';

  void actionShareVideo(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 12),
        children: [
          DialogOption(
            child: const Text('复制链接'),
            onPressed: () {
              Get.back();
              Utils.copyText(audioUrl);
            },
          ),
          DialogOption(
            child: const Text('其它app打开'),
            onPressed: () {
              Get.back();
              PageUtils.launchURL(audioUrl);
            },
          ),
          if (PlatformUtils.isMobile)
            DialogOption(
              onPressed: _onShareUrl,
              child: const Text('分享视频'),
            ),
          DialogOption(
            onPressed: () => _onShareToDyn(context),
            child: const Text('分享至动态'),
          ),
          if (isUgc)
            DialogOption(
              onPressed: () => _onShareToMsg(context),
              child: const Text('分享至消息'),
            ),
        ],
      ),
    );
  }

  void _onShareUrl() {
    Get.back();
    if (audioItem.value case DetailItem(:final arc, :final owner)) {
      ShareUtils.shareText(
        '${arc.title} '
        'UP主: ${owner.name}'
        ' - $audioUrl',
      );
    }
  }

  void _onShareToDyn(BuildContext context) {
    Get.back();
    if (audioItem.value case DetailItem(:final arc, :final owner)) {
      showModalBottomSheet(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (context) => RepostPanel(
          rid: oid.toInt(),
          dynType: isUgc ? 8 : 256,
          pic: arc.cover,
          title: arc.title,
          uname: owner.name,
        ),
      );
    }
  }

  void _onShareToMsg(BuildContext context) {
    Get.back();
    if (audioItem.rawValue case DetailItem(:final arc, :final owner)) {
      try {
        PageUtils.pmShare(
          context,
          content: {
            "id": oid.toString(),
            "title": arc.title,
            "headline": arc.title,
            "source": 5,
            "thumb": arc.cover,
            "author": owner.name,
            "author_id": owner.mid.toString(),
          },
        );
      } catch (e) {
        SmartDialog.showToast(e.toString());
      }
    }
  }

  @override
  bool playPrev() {
    if (audioItem.rawValue case final item?) {
      final parts = item.parts;
      if (parts.length > 1) {
        final currentSubId = subId.firstOrNull;
        final prevIndex = parts.indexWhere((e) => e.subId == currentSubId) - 1;
        if (prevIndex >= 0) {
          cancelPendingErrorRecovery();
          final prevPart = parts[prevIndex];
          final nextOid = prevPart.oid;
          final nextSubId = [prevPart.subId];
          final seq = ++_playSeq;
          _queryPlayUrl(
            seq: seq,
            targetOid: nextOid,
            targetSubId: nextSubId,
            onSuccess: () {
              oid = nextOid;
              subId = nextSubId;
              videoDetailController = null;
              notifyVideoDetailChange(
                item,
                prevPart.subId.toInt(),
                hashCode.toString(),
              );
            },
          );
          return true;
        }
      }
    }
    if (index != null && playlist != null && player != null) {
      final prev = index! - 1;
      if (prev >= 0 && prev < playlist!.length) {
        cancelPendingErrorRecovery();
        if (prev == 0 && _prev != null && !_isLoadingPrev) {
          _queryPlayList(isLoadPrev: true);
        }
        playIndex(prev);
        return true;
      }
    }
    return false;
  }

  @override
  bool playNext() {
    if (audioItem.rawValue case final item?) {
      final parts = item.parts;
      if (parts.length > 1) {
        final currentSubId = subId.firstOrNull;
        final nextIndex = parts.indexWhere((e) => e.subId == currentSubId) + 1;
        if (nextIndex > 0 && nextIndex < parts.length) {
          cancelPendingErrorRecovery();
          final nextPart = parts[nextIndex];
          final nextOid = nextPart.oid;
          final nextSubId = [nextPart.subId];
          final seq = ++_playSeq;
          _queryPlayUrl(
            seq: seq,
            targetOid: nextOid,
            targetSubId: nextSubId,
            onSuccess: () {
              oid = nextOid;
              subId = nextSubId;
              videoDetailController = null;
              notifyVideoDetailChange(
                item,
                nextPart.subId.toInt(),
                hashCode.toString(),
              );
            },
          );
          return true;
        }
      }
    }
    if (index != null && playlist != null && player != null) {
      final next = index! + 1;
      if (next >= 0 && next < playlist!.length) {
        cancelPendingErrorRecovery();
        if (next == playlist!.length - 1 && _next != null && !_isLoadingNext) {
          _queryPlayList(isLoadNext: true);
        }
        playIndex(next);
        return true;
      }
    }
    return false;
  }

  @override
  void playIndex(int index, {List<Int64>? subId}) {
    if (playlist == null || index < 0 || index >= playlist!.length) return;
    if (index == this.index && subId == null) return;
    cancelPendingErrorRecovery();
    final audioItem = playlist![index];
    final item = audioItem.item;
    final nextOid = item.oid;
    final nextSubId =
        subId ??
        (item.subId.isNotEmpty
            ? item.subId
            : [audioItem.parts.firstOrNull?.subId ?? nextOid]);
    final nextItemType = item.itemType;
    final seq = ++_playSeq;
    _queryPlayUrl(
      seq: seq,
      targetOid: nextOid,
      targetSubId: nextSubId,
      targetItemType: nextItemType,
      onSuccess: () {
        int? resolvedIdx;
        if (playlist case final list?) {
          final byRef = list.indexOf(audioItem);
          if (byRef != -1) {
            resolvedIdx = byRef;
          } else {
            final byOid = list.indexWhere((e) => e.item.oid == nextOid);
            if (byOid != -1) {
              resolvedIdx = byOid;
            }
          }
        }
        this.index = resolvedIdx ?? index;
        oid = nextOid;
        this.subId = nextSubId;
        itemType = nextItemType;
        videoDetailController = null;
        updateCurrItem(audioItem);
      },
    );
  }

  @override
  (Object, int) get getFavRidType => (oid, isUgc ? 2 : 12);

  @override
  void updateFavCount(int count) {
    try {
      audioItem.value!.stat
        ..hasFav = count > 0
        ..favourite += count;
      audioItem.refresh();
    } catch (_) {}
  }

  Future<void> loadPrev(BuildContext context) async {
    if (_prev == null || _isLoadingPrev || playlist == null) return;
    final length = playlist!.length;
    await _queryPlayList(isLoadPrev: true);
    if (isClosed || !context.mounted || playlist == null) return;
    if (length != playlist!.length) {
      context.refresh();
    }
  }

  Future<void> loadNext(BuildContext context) async {
    if (_next == null || _isLoadingNext || playlist == null) return;
    final length = playlist!.length;
    await _queryPlayList(isLoadNext: true);
    if (isClosed || !context.mounted || playlist == null) return;
    if (length != playlist!.length) {
      context.refresh();
    }
  }

  void onChangeOrder(ListOrder value) {
    if (order != value) {
      order = value;
      _queryPlayList(isInit: true);
    }
  }
}

extension on DashItem {
  Iterable<String> get playUrls sync* {
    yield baseUrl;
    yield* backupUrl;
  }
}

extension on ResponseUrl {
  Iterable<String> get playUrls sync* {
    yield url;
    yield* backupUrl;
  }
}
