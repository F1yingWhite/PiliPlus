import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/music/bgm_detail.dart';
import 'package:PiliPlus/models_new/music/bgm_recommend_list.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';

abstract final class MusicHttp {
  static Future<LoadingState<MusicDetail>> bgmDetail(String musicId) async {
    final res = await Request().get(
      Api.bgmDetail,
      queryParameters: await WbiSign.makSign({
        'music_id': musicId,
        'relation_from': 'bgm_page',
      }),
    );
    if (res.data case {'code': 0, 'data': final Map<String, dynamic> resData}) {
      return Success(MusicDetail.fromJson(resData));
    } else {
      return Error(res.data is Map ? res.data['message']?.toString() : null);
    }
  }

  static Future<LoadingState<void>> wishUpdate(
    String musicId,
    bool hasLike,
  ) async {
    final res = await Request().post(
      Api.wishUpdate,
      data: {
        'music_id': musicId,
        'state': hasLike ? 2 : 1,
        'csrf': Accounts.main.csrf,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data case {'code': 0}) {
      return const Success(null);
    } else {
      return Error(res.data is Map ? res.data['message']?.toString() : null);
    }
  }

  static Future<LoadingState<List<BgmRecommend>?>> bgmRecommend(
    String musicId,
  ) async {
    final res = await Request().get(
      Api.bgmRecommend,
      queryParameters: {
        'music_id': musicId,
      },
    );
    if (res.data case {'code': 0}) {
      final data = res.data['data'];
      return Success(
        data is Map && data['list'] is List
            ? (data['list'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(BgmRecommend.fromJson)
                  .toList()
            : null,
      );
    } else {
      return Error(res.data is Map ? res.data['message']?.toString() : null);
    }
  }
}
