import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:brotli/brotli.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_http2_adapter/dio_http2_adapter.dart';
import 'package:flutter/foundation.dart' show kDebugMode, listEquals;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

class Request {
  static final gzip = ZLibDecoder(gzip: true);
  static const brotli = BrotliDecoder();

  static final Request _instance = Request._internal();
  static late AccountManager accountManager;
  static final _enableHttp2 = Pref.enableHttp2;
  static late final Dio dio;
  static Dio? _http11Dio;
  static Dio get http11Dio {
    Request();
    return _http11Dio ??= _enableHttp2 ? _cloneHttp11Dio() : dio;
  }
  factory Request() => _instance;

  /// 设置cookie
  static void setCookie({bool deferWebCookie = false}) {
    accountManager = AccountManager();
    dio.interceptors.add(accountManager);
    _http11Dio = null;
    Accounts.refresh(activateNetwork: !deferWebCookie);
    if (!deferWebCookie && Accounts.main.isLogin) {
      final res = LoginUtils.setWebCookie();
      if (res is Future) {
        unawaited(res.catchError((_) {}));
      }
    }

    if (Accounts.main.isLogin) {
      final coin = Pref.userInfoCache?.money;
      if (coin == null) {
        if (!deferWebCookie) {
          setCoin();
        }
      } else {
        GlobalData().coins = coin;
      }
    }
  }

  static Timer? _webCookieSyncTimer;

  /// Post-first-frame auth sync: fetches uncached coin count and delays
  /// WebView cookie sync (on OHOS/Windows, defers native web engine cookie sync
  /// lazily until the first WebView opens) so cold start avoids spinning up
  /// the ~10MB+ native web engine before the first screen settles.
  static void syncPostFrameAuth() {
    unawaited(Accounts.activatePendingAccounts());
    if (!Accounts.main.isLogin) return;
    if (Pref.userInfoCache?.money == null) {
      setCoin();
    }
    if (PlatformUtils.isOhos) {
      LoginUtils.markOhosWebCookieDirty();
      return;
    }
    if (Platform.isWindows && !LoginUtils.isWebViewActivated) {
      LoginUtils.setWebCookie();
      return;
    }
    _webCookieSyncTimer?.cancel();
    _webCookieSyncTimer = Timer(const Duration(seconds: 2), () {
      _webCookieSyncTimer = null;
      if (!Accounts.main.isLogin) return;
      if (!LoginUtils.needsLazyWebViewInit &&
          (Platform.isAndroid || LoginUtils.isWebViewActivated)) {
        return;
      }
      final res = LoginUtils.setWebCookie();
      if (res is Future) {
        unawaited(res.catchError((_) {}));
      }
    });
  }

  static Future<void> setCoin() async {
    final res = await UserHttp.getCoin();
    if (res case Success(:final response)) {
      GlobalData().coins = response;
    }
  }

  static final Set<Account> _activatingBuvid = Set<Account>.identity();

  static Future<void> buvidActive(Account account) async {
    if (account.activated || !_activatingBuvid.add(account)) return;
    try {
      // final html = await Request().get(Api.dynamicSpmPrefix,
      //     options: Options(extra: {'account': account}));
      // final String spmPrefix = _spmPrefixExp.firstMatch(html.data)!.group(1)!;
      final String randPngEnd = base64.encode([
        ...Iterable<int>.generate(32, (_) => Utils.random.nextInt(256)),
        0,
        0,
        0,
        0,
        73,
        69,
        78,
        68,
        ...Iterable<int>.generate(4, (_) => Utils.random.nextInt(256)),
      ]);

      final jsonData = json.encode({
        '3064': 1,
        '39c8': '333.1387.fp.risk',
        '3c43': {
          'adca': 'Linux',
          'bfe9': randPngEnd.substring(randPngEnd.length - 50),
        },
      });

      final res = await Request().post(
        Api.activateBuvidApi,
        data: {'payload': jsonData},
        options: Options(
          extra: {'account': account, 'silent': true},
          contentType: Headers.jsonContentType,
        ),
      );
      if (res.data is Map && res.data['code'] == 0) {
        account.activated = true;
      }
    } catch (_) {
    } finally {
      _activatingBuvid.remove(account);
    }
  }

  static Dio _cloneHttp11Dio() {
    final h11 = dio.clone(
      httpClientAdapter:
          (dio.httpClientAdapter as Http2Adapter).fallbackAdapter,
    );
    final interceptors = h11.interceptors;
    for (var i = 0; i < interceptors.length; i++) {
      final elem = interceptors[i];
      if (elem is RetryInterceptor) {
        interceptors[i] = elem.copyWith(client: h11);
        break;
      }
    }
    return h11;
  }

  static Timer? _networkChangeDebounce;
  static DateTime? _lastFailureResetAt;
  static _MobileLifecycleObserver? _mobileLifecycleObserver;

  static void _onConnectivityChanged(List<ConnectivityResult> result) {
    if (listEquals(result, const [ConnectivityResult.none])) {
      return;
    }
    WbiSign.clearFailureCooldown();
    _networkChangeDebounce?.cancel();
    _networkChangeDebounce = Timer(
      const Duration(milliseconds: 500),
      () => _resetAdaptersForNetworkChange(force: false),
    );
  }

  static void _watchConnectivity() {
    try {
      Connectivity()
          .onConnectivityChanged
          .skip(1)
          .listen(_onConnectivityChanged, onError: (_) {});
    } catch (_) {}
  }

  static void _watchMobileLifecycle() {
    if (_mobileLifecycleObserver != null) return;
    try {
      final observer = _MobileLifecycleObserver();
      WidgetsBinding.instance.addObserver(observer);
      _mobileLifecycleObserver = observer;
    } catch (_) {}
  }

  /// Recycles idle pooled sockets on mobile platforms after a transport/socket
  /// error so retries establish fresh connections instead of reusing stale sockets.
  static void resetAdaptersOnConnectionFailure() {
    if (!PlatformUtils.isMobile) return;
    final now = DateTime.now();
    final last = _lastFailureResetAt;
    if (last != null && now.difference(last).inMilliseconds < 2000) {
      return;
    }
    _lastFailureResetAt = now;
    _resetAdaptersForNetworkChange(force: false);
  }

  static (IOHttpClientAdapter, ConnectionManager?) _createPool() {
    final bool enableSystemProxy;
    late final String systemProxyHost;
    late final int? systemProxyPort;
    if (Pref.enableSystemProxy) {
      systemProxyHost = Pref.systemProxyHost.trim();
      systemProxyPort = int.tryParse(Pref.systemProxyPort.trim());
      enableSystemProxy =
          systemProxyHost.isNotEmpty &&
          systemProxyPort != null &&
          systemProxyPort > 0 &&
          systemProxyPort <= 65535;
    } else {
      enableSystemProxy = false;
    }

    final allowBadCert = kDebugMode || Pref.badCertificateCallback;

    final http11Adapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient()
          ..idleTimeout = const Duration(seconds: 15)
          ..autoUncompress = false; // Http2Adapter没有自动解压, 统一行为
        if (enableSystemProxy) {
          client.findProxy = (_) => 'PROXY $systemProxyHost:$systemProxyPort';
        }
        if (allowBadCert) {
          client.badCertificateCallback = (cert, host, port) => true;
        }
        return client;
      },
    );

    final connectionManager = _enableHttp2
        ? ConnectionManager(
            idleTimeout: const Duration(seconds: 15),
            // 同时声明 http/1.1：只提供 http/1.1 的服务端（RFC 7301 严格实现）
            // 会抛 DioH2NotSupportedException 并落到 fallbackAdapter，
            // 否则 TLS 握手阶段就被 no_application_protocol 拒绝。
            supportedProtocols: const ['h2', 'http/1.1'],
            onClientCreate: enableSystemProxy
                ? (_, config) {
                    config.proxy = Uri(
                      scheme: 'http',
                      host: systemProxyHost,
                      port: systemProxyPort,
                    );
                    if (allowBadCert) {
                      config.onBadCertificate = (_) => true;
                    }
                  }
                : allowBadCert
                ? (_, config) => config.onBadCertificate = (_) => true
                : null,
          )
        : null;
    return (http11Adapter, connectionManager);
  }

  @pragma('vm:notify-debugger-on-exception')
  static void _resetAdaptersForNetworkChange({bool force = true}) {
    try {
      final (h11, connectionManager) = _createPool();
      if (connectionManager != null) {
        (dio.httpClientAdapter as Http2Adapter)
          ..connectionManager.close(force: force)
          ..connectionManager = connectionManager
          ..fallbackAdapter.close(force: force)
          ..fallbackAdapter = h11;
        _http11Dio?.httpClientAdapter = h11;
      } else {
        dio
          ..httpClientAdapter.close(force: force)
          ..httpClientAdapter = h11;
      }
    } catch (_) {}
  }

  /*
   * config it and create
   */
  Request._internal() {
    //BaseOptions、Options、RequestOptions 都可以配置参数，优先级别依次递增，且可以根据优先级别覆盖参数
    BaseOptions options = BaseOptions(
      //请求基地址,可以包含子路径
      baseUrl: HttpString.apiBaseUrl,
      //连接服务器超时时间，单位是毫秒.
      connectTimeout: const Duration(milliseconds: 10000),
      //发送数据超时时间，单位是毫秒.
      sendTimeout: const Duration(milliseconds: 10000),
      //响应流上前后两次接受到数据的间隔，单位为毫秒。
      receiveTimeout: const Duration(milliseconds: 10000),
      //Http请求头.
      headers: {
        'user-agent': 'Dart/3.6 (dart:io)', // Http2Adapter不会自动添加标头
        if (!_enableHttp2) 'connection': 'keep-alive',
        'accept-encoding': 'br,gzip',
      },
      responseDecoder: _responseDecoder, // Http2Adapter没有自动解压
      persistentConnection: true,
    );

    final (h11, connectionManager) = _createPool();

    dio = Dio(options)
      ..httpClientAdapter = _enableHttp2
          ? Http2Adapter(connectionManager, fallbackAdapter: h11)
          : h11;

    // 先于其他Interceptor（即使 retryCount == 0 也保留，用于处理 3xx 重定向与连接池重置）
    dio.interceptors.add(
      RetryInterceptor(
        dio,
        Pref.retryCount,
        Pref.retryDelay,
        onResetConnection: PlatformUtils.isMobile
            ? resetAdaptersOnConnectionFailure
            : null,
        onRedirectResponse: AccountManager.saveResponseCookies,
      ),
    );

    // 日志拦截器 输出请求、响应内容
    if (kDebugMode) {
      dio.interceptors.add(
        LogInterceptor(
          request: false,
          requestHeader: false,
          responseHeader: false,
        ),
      );
    }

    dio
      ..transformer = BackgroundTransformer()
      ..options.validateStatus = (int? status) {
        return status != null && status >= 200 && status < 300;
      };

    if (PlatformUtils.isMobile) {
      try {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _watchConnectivity();
          _watchMobileLifecycle();
        });
      } catch (_) {}
    }
  }

  /*
   * get请求
   */
  Future<Response> get<T>(
    String url, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    try {
      return await dio.get<T>(
        url,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      return Response(
        data: {
          'message': await AccountManager.dioError(e),
        }, // 将自定义 Map 数据赋值给 Response 的 data 属性
        statusCode: e.response?.statusCode ?? -1,
        requestOptions: e.requestOptions,
      );
    }
  }

  /*
   * post请求
   */
  Future<Response> post<T>(
    String url, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    // if (kDebugMode) debugPrint('post-data: $data');
    try {
      return await dio.post<T>(
        url,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      AccountManager.toast(e);
      return Response(
        data: {
          'message': await AccountManager.dioError(e),
        }, // 将自定义 Map 数据赋值给 Response 的 data 属性
        statusCode: e.response?.statusCode ?? -1,
        requestOptions: e.requestOptions,
      );
    }
  }

  Future<Response> request<T>(
    String url, {
    Map<String, dynamic>? queryParameters,
    Object? data,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    try {
      return await dio.request<T>(
        url,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      return Response(
        data: {
          'message': await AccountManager.dioError(e),
        }, // 将自定义 Map 数据赋值给 Response 的 data 属性
        statusCode: e.response?.statusCode ?? -1,
        requestOptions: e.requestOptions,
      );
    }
  }

  /*
   * 下载文件
   */
  Future<Response> downloadFile(
    String urlPath,
    String savePath, {
    CancelToken? cancelToken,
  }) async {
    try {
      return await dio.download(
        urlPath,
        savePath,
        cancelToken: cancelToken,
        options: Options(headers: const {'accept-encoding': 'identity'}),
        // onReceiveProgress: (int count, int total) {
        // 进度
        // if (kDebugMode) debugPrint("$count $total");
        // },
      );
      // if (kDebugMode) debugPrint('downloadFile success: ${response.data}');
    } on DioException catch (e) {
      // if (kDebugMode) debugPrint('downloadFile error: $e');
      return Response(
        data: {
          'message': await AccountManager.dioError(e),
        },
        statusCode: e.response?.statusCode ?? -1,
        requestOptions: e.requestOptions,
      );
    }
  }

  static List<int> responseBytesDecoder(
    List<int> responseBytes,
    Map<String, List<String>> headers,
  ) {
    if (responseBytes.isEmpty) return responseBytes;
    return switch (headers['content-encoding']?.firstOrNull
        ?.trim()
        .toLowerCase()) {
      'gzip' => gzip.convert(responseBytes),
      'br' => brotli.convert(responseBytes),
      _ => responseBytes,
    };
  }

  static String _responseDecoder(
    List<int> responseBytes,
    RequestOptions options,
    ResponseBody responseBody,
  ) => utf8.decode(
    responseBytesDecoder(responseBytes, responseBody.headers),
    allowMalformed: true,
  );
}

class _MobileLifecycleObserver with WidgetsBindingObserver {
  bool _wasBackgrounded = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _wasBackgrounded = true;
      case AppLifecycleState.resumed:
        if (_wasBackgrounded) {
          _wasBackgrounded = false;
          // Mobile OSes suspend background apps and reclaim idle TCP sockets;
          // clear WBI failure cooldown and drop idle pooled sockets before
          // foreground resume polling fires.
          WbiSign.clearFailureCooldown();
          Request._resetAdaptersForNetworkChange(force: false);
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }
}
