// edit from package:dio_cookie_manager
import 'dart:io';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/api_type.dart';
import 'package:PiliPlus/utils/app_sign.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:collection/collection.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

final _setCookieReg = RegExp('(?<=)(,)(?=[^;]+?=)');

class AccountManager extends Interceptor {
  AccountManager();

  static final Map<String, AccountType> _apiAccountMap = () {
    final map = <String, AccountType>{};
    for (final type in AccountType.values) {
      final apis = ApiType.apiTypeSet[type];
      if (apis != null) {
        for (final api in apis) {
          map.putIfAbsent(api, () => type);
        }
      }
    }
    return map;
  }();

  static String getCookies(List<Cookie> cookies) {
    // Sort cookies by path (longer path first).
    cookies.sort((a, b) {
      if (a.path == null && b.path == null) {
        return 0;
      } else if (a.path == null) {
        return -1;
      } else if (b.path == null) {
        return 1;
      } else {
        return b.path!.length.compareTo(a.path!.length);
      }
    });
    return cookies.map((cookie) => '${cookie.name}=${cookie.value}').join('; ');
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final path = options.path;

    final account = _bindRequestAccount(options);

    if (account is NoAccount || _skipCookie(path)) return handler.next(options);

    if (!account.isLogin && path == Api.heartBeat) {
      return handler.reject(
        DioException.requestCancelled(requestOptions: options, reason: null),
        false,
      );
    }

    if (account is AnonymousAccount) {
      account.ensureBuvidInitialized();
    }

    final isApp = path.startsWith(HttpString.appBaseUrl);

    if (isApp && options.responseType == ResponseType.bytes) {
      options.headers.addAll(account.grpcHeaders);
      return handler.next(options);
    }

    options.headers
      ..addAll(account.headers)
      ..['referer'] ??= HttpString.baseUrl;

    // app端不需要管理cookie
    if (isApp) {
      // if (kDebugMode) debugPrint('is app: ${options.path}');
      final dataPtr = (options.method == 'POST' && options.data is Map
          ? (options.data as Map).cast<String, dynamic>()
          : options.queryParameters);
      if (dataPtr.isNotEmpty) {
        if (!account.accessKey.isNullOrEmpty) {
          dataPtr['access_key'] = account.accessKey!;
        }
        AppSign.appSign(dataPtr..remove('sign'));
        // if (kDebugMode) debugPrint(dataPtr.toString());
      }
      return handler.next(options);
    } else {
      account.cookieJar
          .loadForRequest(options.uri)
          .then((cookies) {
            final previousCookies = options.headers[HttpHeaders.cookieHeader];
            final mergedCookies = <String, Cookie>{};
            if (previousCookies is String && previousCookies.isNotEmpty) {
              for (final raw in previousCookies.split(';')) {
                final trimmed = raw.trim();
                if (trimmed.isEmpty) continue;
                try {
                  final cookie = Cookie.fromSetCookieValue(trimmed);
                  mergedCookies[cookie.name] = cookie;
                } catch (_) {}
              }
            }
            for (final cookie in cookies) {
              mergedCookies[cookie.name] = cookie;
            }
            final newCookies = getCookies(mergedCookies.values.toList());
            options.headers[HttpHeaders.cookieHeader] = newCookies.isNotEmpty
                ? newCookies
                : '';
            handler.next(options);
          })
          .catchError((Object e, StackTrace s) {
            final err = DioException(
              requestOptions: options,
              error: e,
              stackTrace: s,
            );
            handler.reject(err, true);
          });
    }
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (_boundRequestAccount(response.requestOptions) case final account?) {
      _saveCookies(account, response).then(
        (_) => handler.next(response),
        onError: (_, _) => handler.next(response),
      );
    } else {
      return handler.next(response);
    }
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    if (options.responseType == ResponseType.stream) {
      return handler.next(err);
    }

    if (options.method != 'POST') toast(err);

    if (err.response case final res?) {
      if (_boundRequestAccount(options) case final account?) {
        _saveCookies(account, res).then(
          (_) => handler.next(err),
          onError: (Object e, StackTrace s) => handler.next(
            DioException(
              requestOptions: options,
              error: e,
              stackTrace: s,
            ),
          ),
        );
        return;
      }
    }
    return handler.next(err);
  }

  static void toast(DioException err) {
    if (err.type == DioExceptionType.cancel ||
        err.requestOptions.cancelToken?.isCancelled == true) {
      return;
    }
    const skipShow = [
      'heartbeat',
      'history/report',
      'roomEntryAction',
      'seg.so',
      'DmSegMobile',
      'DmView',
      'DynRed',
      'GetTotalUnread',
      'pbp/data',
      'videoshot',
      'viewedVideoSponsorTime',
      'online/total',
      'github',
      'hdslb.com',
      'biliimg.com',
      'site/getCoin',
    ];
    String url = err.requestOptions.uri
        .replace(query: '')
        .toString()
        .replaceFirst('?', '');
    if (kDebugMode) debugPrint('🌹🌹ApiInterceptor: $url\n$err');
    if (err.requestOptions.extra['silent'] == true ||
        skipShow.any(url.contains) ||
        (url.contains('skipSegments') && err.requestOptions.method == 'GET')) {
      // skip
    } else {
      dioError(err).then((res) => SmartDialog.showToast(res + url));
    }
  }

  static Future<Map<String, String>> _loadCookieValues(
    Account account,
    Uri uri,
  ) async {
    final existing = await account.cookieJar.loadForRequest(uri);
    return {for (final cookie in existing) cookie.name: cookie.value};
  }

  static bool _cookieMapsEqual(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static Future<void> _saveCookies(Account account, Response response) async {
    final setCookies = response.headers[HttpHeaders.setCookieHeader];
    if (setCookies == null || setCookies.isEmpty) {
      return;
    }
    final List<Cookie> cookies = <Cookie>[];
    for (final str in setCookies) {
      for (final raw in str.split(_setCookieReg)) {
        if (raw.isEmpty) continue;
        try {
          cookies.add(Cookie.fromSetCookieValue(raw));
        } catch (_) {}
      }
    }
    if (cookies.isEmpty) {
      return;
    }
    final statusCode = response.statusCode ?? 0;
    final locations = response.headers[HttpHeaders.locationHeader] ?? const [];
    final isRedirectRequest = statusCode >= 300 && statusCode < 400;
    final originalUri = response.requestOptions.uri;
    final realUri = originalUri.resolveUri(response.realUri);
    final redirectUris = isRedirectRequest && locations.isNotEmpty
        ? locations
              .map((location) => response.realUri.resolve(location))
              .toList(growable: false)
        : const <Uri>[];
    final targetUris = <Uri>[realUri, ...redirectUris];
    List<Map<String, String>>? beforeSnapshots;
    if (account is LoginAccount) {
      beforeSnapshots = await Future.wait(
        targetUris.map((uri) => _loadCookieValues(account, uri)),
      );
    }
    await account.cookieJar.saveFromResponse(realUri, cookies);
    if (redirectUris.isNotEmpty) {
      await Future.wait(
        redirectUris.map(
          (uri) => account.cookieJar.saveFromResponse(uri, cookies),
        ),
      );
    }
    if (beforeSnapshots != null) {
      final afterSnapshots = await Future.wait(
        targetUris.map((uri) => _loadCookieValues(account, uri)),
      );
      var changed = false;
      for (var i = 0; i < beforeSnapshots.length; i++) {
        if (!_cookieMapsEqual(beforeSnapshots[i], afterSnapshots[i])) {
          changed = true;
          break;
        }
      }
      if (changed) {
        await account.onChange();
      }
    }
  }

  static bool _skipCookie(String path) {
    return path.contains('hdslb.com') || path.contains('biliimg.com');
  }

  static Account _findAccount(String path) => ApiType.loginApi.contains(path)
      ? AnonymousAccount()
      : Accounts.get(_apiAccountMap[path] ?? AccountType.main);

  static Account _bindRequestAccount(RequestOptions options) {
    assert(options.extra['account'] is Account?);
    return options.extra['account'] ??= _findAccount(options.path);
  }

  static Account? _boundRequestAccount(RequestOptions options) {
    final path = options.path;
    final account = options.extra['account'];
    if (account is! Account ||
        account is NoAccount ||
        path.startsWith(HttpString.appBaseUrl) ||
        _skipCookie(path)) {
      return null;
    }
    return account;
  }

  static Future<String> dioError(DioException error) async {
    switch (error.type) {
      case .badCertificate:
        return '证书有误！';
      case .badResponse:
        return '服务器异常，请稍后重试！';
      case .cancel:
        return '请求已被取消，请重新请求';
      case .connectionError:
        return '连接错误，请检查网络设置';
      case .connectionTimeout:
        return '网络连接超时，请检查网络设置';
      case .receiveTimeout:
        return '响应超时，请稍后重试！';
      case .sendTimeout:
        return '发送请求超时，请检查网络设置';
      case .transformTimeout:
        return '转换响应数据超时！';
      case .unknown:
        String desc;
        try {
          desc = PlatformUtils.isMobile
              ? (await Connectivity().checkConnectivity()).firstOrNull?.desc ??
                    ''
              : '';
        } catch (_) {
          desc = '';
        }
        return '$desc网络异常 ${error.error}';
    }
  }
}

extension _ConnectivityResultExt on ConnectivityResult {
  String get desc => switch (this) {
    ConnectivityResult.bluetooth => '蓝牙',
    ConnectivityResult.wifi => 'Wi-Fi',
    ConnectivityResult.ethernet => '局域',
    ConnectivityResult.mobile => '流量',
    ConnectivityResult.none => '无',
    ConnectivityResult.vpn => '代理',
    ConnectivityResult.satellite => '卫星',
    ConnectivityResult.other => '其他',
  };
}
