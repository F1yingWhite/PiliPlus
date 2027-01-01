import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart'
    show RefreshIndicatorState;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/common/member/archive_order_type_app.dart';
import 'package:PiliPlus/models/common/member/archive_sort_type_app.dart';
import 'package:PiliPlus/models/common/member/contribute_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models_new/space/space_archive/data.dart';
import 'package:PiliPlus/models_new/space/space_archive/episodic_button.dart';
import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/member/controller.dart';
import 'package:PiliPlus/utils/extension/dimension_ext.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:flutter/widgets.dart' show GlobalKey;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class MemberVideoCtr
    extends CommonListController<SpaceArchiveData, SpaceArchiveItem>
    with CommonReloadMixin {
  MemberVideoCtr({
    required this.heroTag,
    required this.type,
    required this.mid,
    required this.seasonId,
    required this.seriesId,
    this.username,
    this.title,
  }) : isVideo = type == .video;

  final String? heroTag;
  final ContributeType type;
  final bool isVideo;
  int? seasonId;
  int? seriesId;
  final int mid;
  late ArchiveOrderTypeApp order = .pubdate;
  late ArchiveSortTypeApp sort = .desc;
  int? count;
  int? next;
  EpisodicButton? episodicButton;
  final String? username;
  final String? title;

  String? firstAid;
  String? lastAid;
  String? fromViewAid;
  final RxBool _isLocating = false.obs;
  bool get isLocating => _isLocating.value;
  void setIsLocating(bool value, {bool isOnlyInnerScroll = true}) {
    _isLocating.value = value;
    if (isOnlyInnerScroll) {
      onlyInnerScroll = value;
    }
  }

  set onlyInnerScroll(bool value) {
    if (!Get.isRegistered<MemberController>(tag: heroTag)) return;
    final state = Get.find<MemberController>(tag: heroTag)
        .nestedKey
        .currentState;
    if (state != null && state.mounted) {
      state.onlyInnerScroll = value;
    }
  }

  bool isLoadPrevious = false;
  bool? hasPrev;

  @override
  GlobalKey<RefreshIndicatorState>? refreshKey;

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future.syncValue(null);
    setIsLocating(false);
    isLoadPrevious = false;
    firstAid = null;
    lastAid = null;
    next = null;
    isEnd = false;
    page = 0;
    return queryData();
  }

  Future<void> locateLastViewed(String aid) async {
    if (isLoading) return;
    setIsLocating(true);
    isLoadPrevious = false;
    firstAid = null;
    lastAid = aid;
    next = null;
    isEnd = false;
    reload = true;
    page = 0;
    loadingState.value = LoadingState.loading();
    await queryData();
  }

  @override
  void onInit() {
    super.onInit();
    if (isVideo) {
      fromViewAid = Get.parameters['from_view_aid'];
      if (fromViewAid?.isNotEmpty ?? false) {
        refreshKey = GlobalKey();
      }
    }
    page = 0;
    queryData();
  }

  @override
  bool customHandleResponse(
    bool isRefresh,
    Success<SpaceArchiveData> response,
  ) {
    final data = response.response;
    final prevLastAid = lastAid;
    episodicButton = data.episodicButton;
    next = data.next;
    if (page == 0 || isLoadPrevious) {
      hasPrev = data.hasPrev;
      if (isLoadPrevious && hasPrev != true) {
        onlyInnerScroll = false;
      }
    }
    if (page == 0 || !isLoadPrevious) {
      if ((isVideo ? data.hasNext == false : data.next == 0) ||
          data.item.isNullOrEmpty) {
        isEnd = true;
      }
    }
    count = type == .season ? data.item?.length : data.count;
    if (page != 0) {
      if (loadingState.value case Success(:final response?)) {
        data.item ??= <SpaceArchiveItem>[];
        if (isLoadPrevious) {
          data.item!.addAll(response);
        } else {
          data.item!.insertAll(0, response);
        }
      }
    }
    firstAid = data.item?.firstOrNull?.param;
    final nextLastAid = data.item?.lastOrNull?.param;
    if (isVideo &&
        page != 0 &&
        !isLoadPrevious &&
        (nextLastAid == null || nextLastAid == prevLastAid)) {
      isEnd = true;
    }
    lastAid = nextLastAid;
    isLoadPrevious = false;
    loadingState.value = Success(data.item);
    return true;
  }

  @override
  bool handleError(String? errMsg) {
    if (isLoadPrevious) {
      isLoadPrevious = false;
      if (errMsg != null && errMsg.isNotEmpty) {
        SmartDialog.showToast(errMsg);
      }
      return true;
    }
    return false;
  }

  @override
  Future<LoadingState<SpaceArchiveData>> customGetData() =>
      MemberHttp.spaceArchive(
        type: type,
        mid: mid,
        aid: isVideo
            ? isLoadPrevious
                  ? firstAid
                  : lastAid
            : null,
        order: isVideo ? order : null,
        sort: isVideo
            ? isLoadPrevious
                  ? .asc
                  : null
            : sort,
        pn: type == .charging ? page : null,
        next: next,
        seasonId: seasonId,
        seriesId: seriesId,
        includeCursor: isLocating && page == 0,
      );

  void queryBySort() {
    if (isLoading) return;
    if (isVideo) {
      setIsLocating(false);
      order = order == .pubdate ? .click : .pubdate;
    } else {
      sort = sort == .desc ? .asc : .desc;
    }
    onReload();
  }

  bool _isPlayAllPending = false;

  Future<void> toViewPlayAll() async {
    if (_isPlayAllPending) return;
    final episodicButton = this.episodicButton;
    if (episodicButton == null) return;
    if (episodicButton.text == '继续播放' &&
        episodicButton.uri?.isNotEmpty == true) {
      final params = Uri.tryParse(episodicButton.uri!)?.queryParameters;
      final oid = params?['oid'];
      final aid = oid != null ? int.tryParse(oid) : null;
      if (params != null && oid != null && aid != null) {
        _isPlayAllPending = true;
        try {
          final bvid = IdUtils.av2bv(aid);
          final res = await SearchHttp.ab2cWithDimension(aid: oid, bvid: bvid);
          if (isClosed) return;
          final cid = res?.cid;
          if (cid != null) {
            PageUtils.toVideoPage(
              aid: aid,
              bvid: bvid,
              cid: cid,
              dimension: res!.dimension,
              // title: res.title,
              extraArguments: {
                'sourceType': SourceType.archive,
                'mediaId': seasonId ?? seriesId ?? mid,
                'oid': oid,
                'favTitle':
                    '$username: ${title ?? episodicButton.text ?? '播放全部'}',
                if (seriesId == null) 'count': ?count,
                if (seasonId != null || seriesId != null)
                  'mediaType': params['page_type'],
                'desc': params['desc'] == '1',
                'sortField': params['sort_field'],
                'isContinuePlaying': true,
              },
            );
          }
        } finally {
          _isPlayAllPending = false;
        }
      }
      return;
    }

    if (loadingState.value case Success(:final response)) {
      if (response == null || response.isEmpty) return;

      for (SpaceArchiveItem element in response) {
        if (element.cid == null || element.bvid == null) {
          continue;
        } else {
          bool desc = seasonId != null ? false : true;
          desc =
              (seasonId != null || seriesId != null) &&
                  (isVideo ? order == .click : sort == .asc)
              ? !desc
              : desc;
          final dimension = element.uri?.dimension;
          PageUtils.toVideoPage(
            bvid: element.bvid,
            cid: element.cid!,
            cover: element.cover,
            title: element.title,
            dimension: dimension,
            extraArguments: {
              'sourceType': SourceType.archive,
              'mediaId': seasonId ?? seriesId ?? mid,
              'oid': IdUtils.bv2av(element.bvid!),
              'favTitle':
                  '$username: ${title ?? episodicButton.text ?? '播放全部'}',
              if (seriesId == null) 'count': ?count,
              if (seasonId != null || seriesId != null)
                'mediaType': episodicButton.uri != null
                    ? Uri.tryParse(
                        episodicButton.uri!,
                      )?.queryParameters['page_type']
                    : null,
              'desc': desc,
              if (isVideo) 'sortField': order == .click ? 2 : 1,
            },
          );
          break;
        }
      }
    }
  }

  @override
  Future<void> onReload() {
    setIsLocating(false);
    return super.onReload();
  }

  @override
  void onClose() {
    onlyInnerScroll = false;
    super.onClose();
  }
}
