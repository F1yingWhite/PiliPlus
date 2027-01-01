import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show MainListReply;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/music.dart';
import 'package:PiliPlus/models_new/music/bgm_detail.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/dyn/common_dyn_controller.dart';
import 'package:get/get.dart';

class MusicDetailController extends CommonDynController with CommonReloadMixin {
  @override
  int oid = 0;
  @override
  int replyType = 47;

  @override
  dynamic get sourceId => oid.toString();

  final infoState = LoadingState<MusicDetail>.loading().obs;

  late final String musicId;
  bool _isFetching = false;

  String get shareUrl =>
      'https://music.bilibili.com/h5/music-detail?music_id=$musicId';

  @override
  void onInit() {
    super.onInit();
    musicId = Get.parameters['musicId'] ?? '';
    getMusicDetail();
  }

  @override
  Future<LoadingState<MainListReply>> customGetData() {
    if (oid == 0) {
      return Future.syncValue(Success(MainListReply()));
    }
    return super.customGetData();
  }

  @override
  Future<void> onRefresh() {
    if (infoState.value is! Success) {
      return getMusicDetail();
    }
    if (oid == 0) {
      loadingState.value = const Success(null);
      return Future.syncValue(null);
    }
    return super.onRefresh();
  }

  Future<void> getMusicDetail() async {
    if (_isFetching) return;
    if (musicId.isEmpty) {
      infoState.value = const Error('无效的音乐ID');
      return;
    }
    _isFetching = true;
    try {
      infoState.value = LoadingState.loading();
      final res = await MusicHttp.bgmDetail(musicId);
      if (isClosed) return;
      if (res case Success(:final response)) {
        final comment = response.musicComment;
        final commentOid = comment?.oid;
        if (commentOid != null && commentOid != 0) {
          oid = commentOid;
          replyType = comment?.pageType ?? 47;
          count.value = comment?.nums ?? -1;
          queryData();
        } else {
          oid = 0;
          loadingState.value = const Success(null);
        }
      }
      infoState.value = res;
    } finally {
      _isFetching = false;
    }
  }
}
