import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:dio/dio.dart';

abstract final class DanmakuFilterHttp {
  static Future<LoadingState<DanmakuBlockDataModel>> danmakuFilter() async {
    final res = await Request().get(Api.danmakuFilter);
    if (res.data case {'code': 0, 'data': final Map<String, dynamic> resData}) {
      return Success(DanmakuBlockDataModel.fromJson(resData));
    } else {
      return Error(res.data is Map ? res.data['message']?.toString() : null);
    }
  }

  static Future<LoadingState<void>> danmakuFilterDel({required int ids}) async {
    final res = await Request().post(
      Api.danmakuFilterDel,
      data: {
        'ids': ids,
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

  static Future<LoadingState<SimpleRule>> danmakuFilterAdd({
    required String filter,
    required int type,
  }) async {
    final res = await Request().post(
      Api.danmakuFilterAdd,
      data: {
        'type': type,
        'filter': filter,
        'csrf': Accounts.main.csrf,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data case {'code': 0, 'data': final Map<String, dynamic> resData}) {
      return Success(SimpleRule.fromJson(resData));
    } else {
      return Error(res.data is Map ? res.data['message']?.toString() : null);
    }
  }
}
