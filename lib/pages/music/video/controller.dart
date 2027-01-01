import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/music.dart';
import 'package:PiliPlus/models_new/music/bgm_detail.dart';
import 'package:PiliPlus/models_new/music/bgm_recommend_list.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:get/get.dart';

typedef MusicRecommendArgs = ({String id, MusicDetail item});

class MusicRecommendController
    extends CommonListController<List<BgmRecommend>?, BgmRecommend> {
  late final String musicId;
  MusicDetail? musicDetail;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is MusicRecommendArgs) {
      musicId = args.id;
      musicDetail = args.item;
      queryData();
    } else {
      musicId = '';
      loadingState.value = const Error('参数错误');
    }
  }

  @override
  void checkIsEnd(int length) {
    isEnd = true;
  }

  @override
  Future<LoadingState<List<BgmRecommend>?>> customGetData() {
    if (musicId.isEmpty) {
      return Future.syncValue(const Error('参数错误'));
    }
    return MusicHttp.bgmRecommend(musicId);
  }
}
