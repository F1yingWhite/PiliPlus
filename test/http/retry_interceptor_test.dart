import 'dart:io' show HandshakeException, HttpException, SocketException;
import 'dart:typed_data';

import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options, int attempt)
  _handler;
  int attempts = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final attempt = attempts++;
    return _handler(options, attempt);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('RetryInterceptor connection reset hook', () {
    test(
      'triggers onResetConnection once on connectionError and succeeds on retry',
      () async {
        var resetCount = 0;
        final dio = Dio()
          ..httpClientAdapter = _ScriptedAdapter((options, attempt) async {
            if (attempt == 0) {
              throw DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
                error: const SocketException('Connection reset by peer'),
              );
            }
            return ResponseBody.fromString('ok', 200);
          });
        dio.interceptors.add(
          RetryInterceptor(
            dio,
            2,
            10,
            onResetConnection: () => resetCount++,
          ),
        );

        final res = await dio.get<String>('https://example.com/test');
        expect(res.data, 'ok');
        expect(resetCount, 1);
      },
    );

    test(
      'triggers onResetConnection on SocketException / HttpException / HandshakeException',
      () async {
        for (final error in <Object>[
          const SocketException('Software caused connection abort'),
          const HttpException('Connection closed before full header was received'),
          const HandshakeException('Connection terminated during handshake'),
        ]) {
          var resetCount = 0;
          final dio = Dio()
            ..httpClientAdapter = _ScriptedAdapter((options, attempt) async {
              if (attempt < 2) {
                throw DioException(
                  requestOptions: options,
                  type: DioExceptionType.unknown,
                  error: error,
                );
              }
              return ResponseBody.fromString('recovered', 200);
            });
          dio.interceptors.add(
            RetryInterceptor(
              dio,
              2,
              10,
              onResetConnection: () => resetCount++,
            ),
          );

          final res = await dio.get<String>('https://example.com/test');
          expect(res.data, 'recovered');
          // Only fires on the first retry (_rt == 0), not repeatedly.
          expect(resetCount, 1);
        }
      },
    );

    test('copyWith preserves onResetConnection callback', () {
      var resetCount = 0;
      final dio = Dio();
      final original = RetryInterceptor(
        dio,
        2,
        10,
        onResetConnection: () => resetCount++,
      );
      final cloned = original.copyWith(client: Dio());
      expect(cloned.onResetConnection, isNotNull);
      cloned.onResetConnection!();
      expect(resetCount, 1);
    });

    test(
      'retries GET on receiveTimeout with connection reset, does not retry POST',
      () async {
        var resetCount = 0;
        final getDio = Dio()
          ..httpClientAdapter = _ScriptedAdapter((options, attempt) async {
            if (attempt == 0) {
              throw DioException(
                requestOptions: options,
                type: DioExceptionType.receiveTimeout,
              );
            }
            return ResponseBody.fromString('recovered_get', 200);
          });
        getDio.interceptors.add(
          RetryInterceptor(
            getDio,
            2,
            10,
            onResetConnection: () => resetCount++,
          ),
        );

        final res = await getDio.get<String>('https://example.com/feed');
        expect(res.data, 'recovered_get');
        expect(resetCount, 1);

        var postAttempts = 0;
        var postResets = 0;
        final postDio = Dio()
          ..httpClientAdapter = _ScriptedAdapter((options, attempt) {
            postAttempts++;
            return Future<ResponseBody>.error(
              DioException(
                requestOptions: options,
                type: DioExceptionType.receiveTimeout,
              ),
            );
          });
        postDio.interceptors.add(
          RetryInterceptor(
            postDio,
            2,
            10,
            onResetConnection: () => postResets++,
          ),
        );

        await expectLater(
          postDio.post<String>('https://example.com/submit'),
          throwsA(isA<DioException>()),
        );
        expect(postAttempts, 1);
        expect(postResets, 0);
      },
    );
  });

  group('RetryInterceptor retry matrix & safeguards', () {
    test(
      'retries GET on connectionError, connectionTimeout, sendTimeout, and receiveTimeout',
      () async {
        for (final type in const <DioExceptionType>[
          DioExceptionType.connectionError,
          DioExceptionType.connectionTimeout,
          DioExceptionType.sendTimeout,
          DioExceptionType.receiveTimeout,
        ]) {
          final adapter = _ScriptedAdapter((options, attempt) async {
            if (attempt == 0) {
              throw DioException(
                requestOptions: options,
                type: type,
              );
            }
            return ResponseBody.fromString('ok_${type.name}', 200);
          });
          final dio = Dio()..httpClientAdapter = adapter;
          dio.interceptors.add(RetryInterceptor(dio, 2, 5));

          final res = await dio.get<String>('https://example.com/${type.name}');
          expect(res.data, 'ok_${type.name}');
          expect(adapter.attempts, 2, reason: 'type=$type');
        }
      },
    );

    test(
      'does not retry non-GET requests (POST/PUT/DELETE) on receiveTimeout',
      () async {
        for (final method in const <String>['POST', 'PUT', 'DELETE']) {
          final adapter = _ScriptedAdapter(
            (options, attempt) => Future<ResponseBody>.error(
              DioException(
                requestOptions: options,
                type: DioExceptionType.receiveTimeout,
              ),
            ),
          );
          final dio = Dio()..httpClientAdapter = adapter;
          dio.interceptors.add(RetryInterceptor(dio, 3, 5));

          await expectLater(
            dio.request<String>(
              'https://example.com/mutate',
              options: Options(method: method),
            ),
            throwsA(isA<DioException>()),
          );
          expect(adapter.attempts, 1, reason: 'method=$method must not retry');
        }
      },
    );

    test('honors max retry count and stops after count + 1 total attempts', () async {
      final adapter = _ScriptedAdapter(
        (options, attempt) => Future<ResponseBody>.error(
          DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          ),
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(RetryInterceptor(dio, 2, 5));

      DioException? caught;
      try {
        await dio.get<String>('https://example.com/always-fail');
      } on DioException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(adapter.attempts, 3);
      expect(caught!.requestOptions.extra['_rt'], 2);
    });

    test('honors count == 0 by performing no retries', () async {
      final adapter = _ScriptedAdapter(
        (options, attempt) => Future<ResponseBody>.error(
          DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          ),
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(RetryInterceptor(dio, 0, 5));

      await expectLater(
        dio.get<String>('https://example.com/no-retry'),
        throwsA(isA<DioException>()),
      );
      expect(adapter.attempts, 1);
    });

    test('preserves silent extra flag across retries and final failure', () async {
      final seenSilentFlags = <Object?>[];
      final adapter = _ScriptedAdapter((options, attempt) {
        seenSilentFlags.add(options.extra['silent']);
        return Future<ResponseBody>.error(
          DioException(
            requestOptions: options,
            type: DioExceptionType.sendTimeout,
          ),
        );
      });
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(RetryInterceptor(dio, 2, 5));

      DioException? caught;
      try {
        await dio.get<String>(
          'https://example.com/silent-call',
          options: Options(extra: <String, Object?>{'silent': true}),
        );
      } on DioException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(seenSilentFlags, <Object?>[true, true, true]);
      expect(caught!.requestOptions.extra['silent'], isTrue);
    });

    test('never retries ResponseType.stream or cancelled requests', () async {
      final streamAdapter = _ScriptedAdapter(
        (options, attempt) => Future<ResponseBody>.error(
          DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          ),
        ),
      );
      final streamDio = Dio()..httpClientAdapter = streamAdapter;
      streamDio.interceptors.add(RetryInterceptor(streamDio, 3, 5));

      await expectLater(
        streamDio.get<ResponseBody>(
          'https://example.com/stream',
          options: Options(responseType: ResponseType.stream),
        ),
        throwsA(isA<DioException>()),
      );
      expect(streamAdapter.attempts, 1);

      final cancelAdapter = _ScriptedAdapter(
        (options, attempt) => Future<ResponseBody>.error(
          DioException(
            requestOptions: options,
            type: DioExceptionType.cancel,
          ),
        ),
      );
      final cancelDio = Dio()..httpClientAdapter = cancelAdapter;
      cancelDio.interceptors.add(RetryInterceptor(cancelDio, 3, 5));

      await expectLater(
        cancelDio.get<String>('https://example.com/cancel'),
        throwsA(isA<DioException>()),
      );
      expect(cancelAdapter.attempts, 1);
    });

    test('follows 303 redirect by switching POST to GET with null data', () async {
      final methods = <String>[];
      final paths = <String>[];
      final adapter = _ScriptedAdapter((options, attempt) async {
        methods.add(options.method);
        paths.add(options.uri.toString());
        if (attempt == 0) {
          return ResponseBody.fromString(
            '',
            303,
            headers: <String, List<String>>{
              'location': <String>['/target'],
            },
          );
        }
        expect(options.data, isNull);
        return ResponseBody.fromString('redirected', 200);
      });
      final dio = Dio(
        BaseOptions(validateStatus: (status) => status != null && status < 300),
      )..httpClientAdapter = adapter;
      dio.interceptors.add(RetryInterceptor(dio, 2, 5));

      final res = await dio.post<String>(
        'https://example.com/start',
        data: <String, Object>{'a': 1},
      );

      expect(res.data, 'redirected');
      expect(res.isRedirect, isTrue);
      expect(res.redirects, hasLength(1));
      expect(methods, <String>['POST', 'GET']);
      expect(paths, <String>[
        'https://example.com/start',
        'https://example.com/target',
      ]);
    });
  });
}
