import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/rpc.pb.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/http/black.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/match.dart';
import 'package:PiliPlus/http/refresh.dart';
import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _CapturedRequest {
  _CapturedRequest(RequestOptions options)
    : uri = options.uri,
      path = options.path,
      method = options.method,
      queryParameters = Map<String, dynamic>.from(options.queryParameters),
      headers = Map<String, dynamic>.from(options.headers);

  final Uri uri;
  final String path;
  final String method;
  final Map<String, dynamic> queryParameters;
  final Map<String, dynamic> headers;

  String? headerValueCaseInsensitive(String name) {
    final target = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target) {
        return entry.value?.toString();
      }
    }
    return null;
  }

  bool hasHeaderCaseInsensitive(String name) {
    final target = name.toLowerCase();
    return headers.keys.any((key) => key.toLowerCase() == target);
  }
}

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this._handler);

  Future<ResponseBody> Function(RequestOptions options, int attempt) _handler;
  final List<_CapturedRequest> captured = <_CapturedRequest>[];
  int attempts = 0;

  set handler(
    Future<ResponseBody> Function(RequestOptions options, int attempt) next,
  ) {
    _handler = next;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    captured.add(_CapturedRequest(options));
    final attempt = attempts++;
    return _handler(options, attempt);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _htmlResponse(String html, {int statusCode = 200}) {
  return ResponseBody.fromString(
    html,
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>['text/html; charset=utf-8'],
    },
  );
}

LoginAccount _createLoginAccount() {
  return LoginAccount(
    cookieJar: BiliCookieJar.fromJson(const <String, String>{
      'SESSDATA': 'sess_from_jar',
      'bili_jct': 'csrf_from_jar',
      'DedeUserID': '123456',
    }),
    accessKey: 'wave_ac1_access_key',
    refresh: 'wave_ac1_refresh_token',
    buvid: 'wave-ac1-test-buvid',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Wave AC1 RetryInterceptor resilience', () {
    test('skips retry when requestOptions.data is FormData', () async {
      final adapter = _ScriptedAdapter((options, attempt) {
        return Future<ResponseBody>.error(
          DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          ),
        );
      });
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(RetryInterceptor(dio, 3, 10));

      final formData = FormData.fromMap(<String, dynamic>{
        'field': 'value',
        'file': MultipartFile.fromBytes(const <int>[1, 2, 3], filename: 'a.bin'),
      });

      await expectLater(
        dio.post<String>('https://example.com/upload', data: formData),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.connectionError,
          ),
        ),
      );
      expect(adapter.attempts, 1);
    });

    test('skips retry when requestOptions.data is Stream', () async {
      final adapter = _ScriptedAdapter((options, attempt) {
        return Future<ResponseBody>.error(
          DioException(
            requestOptions: options,
            type: DioExceptionType.connectionTimeout,
          ),
        );
      });
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(RetryInterceptor(dio, 3, 10));

      final streamData = Stream<List<int>>.fromIterable(const <List<int>>[
        <int>[1, 2, 3],
        <int>[4, 5, 6],
      ]);

      await expectLater(
        dio.post<String>('https://example.com/stream-upload', data: streamData),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.connectionTimeout,
          ),
        ),
      );
      expect(adapter.attempts, 1);
    });

    test(
      'cross-host 3xx redirect clears queryParameters and strips Cookie/Authorization headers case-insensitively',
      () async {
        final adapter = _ScriptedAdapter((options, attempt) async {
          if (attempt == 0) {
            return ResponseBody.fromString(
              '',
              302,
              headers: const <String, List<String>>{
                'location': <String>['https://b.example.com/final'],
              },
            );
          }
          return ResponseBody.fromString('redirected_ok', 200);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 2, 10));

        final response = await dio.get<String>(
          'https://a.example.com/path',
          queryParameters: const <String, dynamic>{
            'w_rid': 'secret',
            'wts': '1',
          },
          options: Options(
            followRedirects: true,
            maxRedirects: 3,
            headers: const <String, dynamic>{
              'CoOkIe': 'SESSDATA=secret_session',
              'AuThOrIzAtIoN': 'Bearer top_secret_token',
              'X-Custom-Header': 'preserve-me',
            },
          ),
        );

        expect(response.statusCode, 200);
        expect(response.data, 'redirected_ok');
        expect(response.isRedirect, isTrue);
        expect(adapter.captured, hasLength(2));

        final first = adapter.captured[0];
        expect(first.uri.toString(), 'https://a.example.com/path?w_rid=secret&wts=1');
        expect(first.hasHeaderCaseInsensitive('cookie'), isTrue);
        expect(first.hasHeaderCaseInsensitive('authorization'), isTrue);

        final redirected = adapter.captured[1];
        expect(redirected.uri.toString(), 'https://b.example.com/final');
        expect(redirected.queryParameters, isEmpty);
        expect(redirected.uri.queryParameters, isNot(contains('w_rid')));
        expect(redirected.uri.queryParameters, isNot(contains('wts')));
        expect(redirected.hasHeaderCaseInsensitive('cookie'), isFalse);
        expect(redirected.hasHeaderCaseInsensitive('authorization'), isFalse);
        expect(
          redirected.headerValueCaseInsensitive('x-custom-header'),
          'preserve-me',
        );
      },
    );

    test(
      'same-host 3xx redirect clears queryParameters while preserving Cookie and Authorization headers',
      () async {
        final adapter = _ScriptedAdapter((options, attempt) async {
          if (attempt == 0) {
            return ResponseBody.fromString(
              '',
              302,
              headers: const <String, List<String>>{
                'location': <String>['https://a.example.com/final'],
              },
            );
          }
          return ResponseBody.fromString('same_host_ok', 200);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 2, 10));

        final response = await dio.get<String>(
          'https://a.example.com/path',
          queryParameters: const <String, dynamic>{
            'w_rid': 'secret',
            'wts': '1',
          },
          options: Options(
            followRedirects: true,
            maxRedirects: 3,
            headers: const <String, dynamic>{
              'Cookie': 'SESSDATA=keep_same_host',
              'Authorization': 'Bearer keep_same_host_token',
            },
          ),
        );

        expect(response.statusCode, 200);
        expect(response.data, 'same_host_ok');
        expect(response.isRedirect, isTrue);
        expect(adapter.captured, hasLength(2));

        final redirected = adapter.captured[1];
        expect(redirected.uri.toString(), 'https://a.example.com/final');
        expect(redirected.queryParameters, isEmpty);
        expect(redirected.uri.queryParameters, isNot(contains('w_rid')));
        expect(redirected.uri.queryParameters, isNot(contains('wts')));
        expect(
          redirected.headerValueCaseInsensitive('cookie'),
          'SESSDATA=keep_same_host',
        );
        expect(
          redirected.headerValueCaseInsensitive('authorization'),
          'Bearer keep_same_host_token',
        );
      },
    );
  });

  group('Wave AC1 AccountManager.onRequest cookie resilience', () {
    test(
      'retrying the same RequestOptions deduplicates cookies so each name appears at most once',
      () async {
        final account = _createLoginAccount();
        final adapter = _ScriptedAdapter((options, attempt) async {
          if (attempt == 0) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            );
          }
          return ResponseBody.fromString('retry_succeeded', 200);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors
          ..add(RetryInterceptor(dio, 2, 10))
          ..add(AccountManager());

        final response = await dio.get<String>(
          'https://api.bilibili.com/x/web-interface/nav',
          options: Options(
            headers: const <String, dynamic>{
              HttpHeaders.cookieHeader: 'SESSDATA=stale_value; custom_k=keep1',
            },
            extra: <String, dynamic>{
              'account': account,
              'silent': true,
            },
          ),
        );

        expect(response.statusCode, 200);
        expect(response.data, 'retry_succeeded');
        expect(adapter.captured, hasLength(2));

        for (var i = 0; i < adapter.captured.length; i++) {
          final req = adapter.captured[i];
          final cookieHeader = req.headerValueCaseInsensitive(
            HttpHeaders.cookieHeader,
          );
          expect(cookieHeader, isNotNull);
          final pairs = cookieHeader!
              .split(';')
              .map((part) => part.trim())
              .where((part) => part.isNotEmpty)
              .toList();
          final names = pairs.map((pair) => pair.split('=').first).toList();
          // Each cookie name appears at most once (no SESSDATA=...; SESSDATA=...).
          expect(names.toSet().length, names.length);
          expect(
            names.where((name) => name == 'SESSDATA').length,
            1,
          );
          // Attempt 0 preserves explicit per-request cookie overrides; retries
          // (_rt != null) prefer fresh cookieJar values over stale headers.
          expect(
            pairs,
            contains(i == 0 ? 'SESSDATA=stale_value' : 'SESSDATA=sess_from_jar'),
          );
          expect(pairs, contains('bili_jct=csrf_from_jar'));
          expect(pairs, contains('custom_k=keep1'));
        }
      },
    );

    test(
      'skips malformed tokens in options.headers["cookie"] without rejecting the request',
      () async {
        final account = _createLoginAccount();
        final adapter = _ScriptedAdapter((options, attempt) async {
          return ResponseBody.fromString('ok_with_malformed_cookie', 200);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(AccountManager());

        final response = await dio.get<String>(
          'https://api.bilibili.com/x/web-interface/nav',
          options: Options(
            headers: const <String, dynamic>{
              HttpHeaders.cookieHeader:
                  'malformed_no_equals; bad name=123; ; =no_name; valid_extra=ok',
            },
            extra: <String, dynamic>{
              'account': account,
              'silent': true,
            },
          ),
        );

        expect(response.statusCode, 200);
        expect(response.data, 'ok_with_malformed_cookie');
        expect(adapter.captured, hasLength(1));

        final cookieHeader = adapter.captured.single.headerValueCaseInsensitive(
          HttpHeaders.cookieHeader,
        );
        expect(cookieHeader, isNotNull);
        final pairs = cookieHeader!
            .split(';')
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .toList();
        expect(pairs, contains('SESSDATA=sess_from_jar'));
        expect(pairs, contains('bili_jct=csrf_from_jar'));
        expect(pairs, contains('valid_extra=ok'));
        expect(cookieHeader, isNot(contains('malformed_no_equals')));
        expect(cookieHeader, isNot(contains('bad name')));
      },
    );
  });

  group('Wave AC1 Request.responseBytesDecoder', () {
    test(
      'empty responseBytes with GZIP or trimmed br encoding returns empty list without throwing',
      () {
        final gzipDecoded = Request.responseBytesDecoder(
          const <int>[],
          const <String, List<String>>{
            'content-encoding': <String>['GZIP'],
          },
        );
        expect(gzipDecoded, isEmpty);

        final brDecoded = Request.responseBytesDecoder(
          const <int>[],
          const <String, List<String>>{
            'content-encoding': <String>[' br '],
          },
        );
        expect(brDecoded, isEmpty);
      },
    );

    test(
      'valid gzip bytes with padded uppercase " GZIP " header decompress cleanly',
      () {
        const plainText = 'Wave AC1 gzip decompression payload';
        final compressed = gzip.encode(utf8.encode(plainText));

        final decoded = Request.responseBytesDecoder(
          compressed,
          const <String, List<String>>{
            'content-encoding': <String>[' GZIP '],
          },
        );

        expect(utf8.decode(decoded), plainText);
      },
    );
  });

  group('Wave AC1 GrpcReq & WAF HTML safety via Request.dio', () {
    late Directory tempDir;
    late HttpClientAdapter originalAdapter;
    late Transformer originalTransformer;
    late _ScriptedAdapter adapter;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'piliplus-wave-ac1-http-test-',
      );
      Hive.init(tempDir.path);
      GStorage.regAdapter();
      GStorage.setting = await Hive.openBox('setting');
      GStorage.localCache = await Hive.openBox('localCache');
      GStorage.video = await Hive.openBox('video');

      await GStorage.setting.putAll(const <String, Object>{
        SettingBoxKey.buvid: 'wave-ac1-test-buvid',
        SettingBoxKey.enableHttp2: false,
        SettingBoxKey.enableSystemProxy: false,
        SettingBoxKey.retryCount: 0,
      });
      await GStorage.localCache.putAll(<String, Object>{
        LocalCacheKey.mixinKey: '0123456789abcdef0123456789abcdef',
        LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
      });

      Request();
      originalAdapter = Request.dio.httpClientAdapter;
      originalTransformer = Request.dio.transformer;
      Request.dio.transformer = SyncTransformer();
    });

    tearDownAll(() async {
      Request.dio
        ..httpClientAdapter = originalAdapter
        ..transformer = originalTransformer;
      await Hive.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    setUp(() {
      adapter = _ScriptedAdapter((_, _) async => _htmlResponse('<html>WAF</html>'));
      Request.dio.httpClientAdapter = adapter;
    });

    tearDown(() {
      Request.dio.httpClientAdapter = originalAdapter;
    });

    test(
      'GrpcReq falls back to decoded Grpc-Message and non-empty gRPC error(status) when Details-Bin is absent',
      () async {
        adapter.handler = (_, _) async => ResponseBody.fromBytes(
          Uint8List(0),
          200,
          headers: const <String, List<String>>{
            'Grpc-Status': <String>['7'],
            'Grpc-Message': <String>['permission%20denied'],
          },
        );

        final withMsg = await GrpcReq.request(
          '/test.Service/WithMessage',
          Status(),
          Status.fromBuffer,
          silent: true,
        );
        expect(
          withMsg,
          isA<Error>().having(
            (e) => e.errMsg,
            'errMsg',
            'permission denied',
          ),
        );

        adapter.handler = (_, _) async => ResponseBody.fromBytes(
          Uint8List(0),
          200,
          headers: const <String, List<String>>{
            'Grpc-Status': <String>['7'],
          },
        );

        final withoutMsg = await GrpcReq.request(
          '/test.Service/WithoutMessage',
          Status(),
          Status.fromBuffer,
          silent: true,
        );
        expect(
          withoutMsg,
          isA<Error>().having(
            (e) => e.errMsg,
            'errMsg',
            'gRPC error (7)',
          ),
        );
      },
    );

    test(
      'RefreshHttp methods return Error cleanly on non-Map WAF HTML response',
      () async {
        final account = _createLoginAccount();

        final oauthRes = await RefreshHttp.oauthInfo(account);
        expect(oauthRes, isA<Error>());

        final refreshRes = await RefreshHttp.refreshToken(account);
        expect(refreshRes, isA<Error>());

        final confirmRes = await RefreshHttp.confirmRefresh(
          account,
          session: 'test_session',
        );
        expect(confirmRes, isA<Error>());
      },
    );

    test(
      'BlackHttp.blackList returns Error cleanly on non-Map WAF HTML response',
      () async {
        final res = await BlackHttp.blackList(pn: 1);
        expect(res, isA<Error>());
      },
    );

    test(
      'MatchHttp.matchInfo returns Error cleanly on non-Map WAF HTML response',
      () async {
        final res = await MatchHttp.matchInfo(12345);
        expect(res, isA<Error>());
      },
    );
  });
}
