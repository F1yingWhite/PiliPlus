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

  String get shareUrl =>
      'https://music.bilibili.com/h5/music-detail?music_id=$musicId';

  @override
  void onInit() {
    super.onInit();
    musicId = Get.parameters['musicId'] ?? '';
    getMusicDetail();
  }

  Future<void> getMusicDetail() async {
    if (musicId.isEmpty) {
      infoState.value = const Error('无效的音乐ID');
      return;
    }
    infoState.value = LoadingState.loading();
    final res = await MusicHttp.bgmDetail(musicId);
    if (isClosed) return;
    if (res case Success(:final response)) {
      final comment = response.musicComment;
      final commentOid = comment?.oid;
      if (commentOid != null) {
        oid = commentOid;
        replyType = comment?.pageType ?? 47;
        count.value = comment?.nums ?? -1;
        queryData();
      } else {
        loadingState.value = const Success(null);
      }
    }
    infoState.value = res;
  }
}
