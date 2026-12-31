import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/app_sign.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:dio/dio.dart' show Headers, Options;
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

abstract final class RefreshHttp {
  static Future<LoadingState<Map>> oauthInfo(LoginAccount account) async {
    final accessKey = account.accessKey;
    if (accessKey == null || accessKey.isEmpty) {
      return const Error('缺少 access_key');
    }
    final params = <String, dynamic>{
      'access_key': accessKey,
    };
    AppSign.appSign(params);
    final res = await Request().get(
      Api.oauthInfo,
      queryParameters: params,
      options: Options(extra: {'account': account, 'silent': true}),
    );
    if (kDebugMode) {
      final json = Utils.jsonEncoder.convert(res.data);
      debugPrint('oauthInfo:\n$json');
    }
    if (res.data case {'code': 0, 'data': final Map map}) {
      return Success(map);
    } else {
      return Error(res.data is Map ? res.data['message']?.toString() : null);
    }
  }

  static Future<LoadingState<Map>> refreshToken(LoginAccount account) async {
    final accessKey = account.accessKey;
    if (accessKey == null || accessKey.isEmpty) {
      return const Error('缺少 access_key');
    }
    final refresh = account.refresh;
    if (refresh == null || refresh.isEmpty) {
      return const Error('缺少刷新凭证');
    }
    final params = <String, dynamic>{
      'access_key': accessKey,
      'refresh_token': refresh,
    };
    AppSign.appSign(params);
    final res = await Request().post(
      Api.refreshToken,
      data: params,
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        extra: {'account': account, 'silent': true},
      ),
    );
    if (kDebugMode) {
      final json = Utils.jsonEncoder.convert(res.data);
      debugPrint('refreshToken:\n$json');
    }
    if (res.data case {'code': 0, 'data': final Map map}) {
      return Success(map);
    } else {
      return Error(res.data is Map ? res.data['message']?.toString() : null);
    }
  }

  static Future<LoadingState<void>> confirmRefresh(
    LoginAccount account, {
    required String session,
  }) async {
    final accessKey = account.accessKey;
    if (accessKey == null || accessKey.isEmpty) {
      return const Error('缺少 access_key');
    }
    final refresh = account.refresh;
    if (refresh == null || refresh.isEmpty) {
      return const Error('缺少刷新凭证');
    }
    final params = <String, dynamic>{
      'access_key': accessKey,
      'refresh_token': refresh,
      'mid': account.mid,
      'session': session,
    };
    AppSign.appSign(params);
    final res = await Request().post(
      Api.confirmRefresh,
      data: params,
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        extra: {'account': account, 'silent': true},
      ),
    );
    if (kDebugMode) {
      final json = Utils.jsonEncoder.convert(res.data);
      debugPrint('confirmRefresh:\n$json');
    }
    if (res.data case {'code': 0}) {
      return const Success(null);
    } else {
      return Error(res.data is Map ? res.data['message']?.toString() : null);
    }
  }
}
