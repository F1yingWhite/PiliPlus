import 'dart:async';
import 'dart:io' show SocketException;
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

class _RecordingErrorHandler extends ErrorInterceptorHandler {
  DioException? nextError;
  DioException? rejectedError;
  Response<dynamic>? resolvedResponse;

  @override
  void next(DioException err) {
    nextError = err;
  }

  @override
  void reject(DioException err, [bool callFollowingErrorInterceptor = false]) {
    rejectedError = err;
  }

  @override
  void resolve(Response<dynamic> response) {
    resolvedResponse = response;
  }
}

void main() {
  group('RetryInterceptor CancelToken safeguards', () {
    test(
      'immediately calls handler.next(err) without retrying when CancelToken is already cancelled before onError',
      () {
        var resetCount = 0;
        final adapter = _ScriptedAdapter(
          (options, attempt) async => ResponseBody.fromString('should_not_run', 200),
        );
        final dio = Dio()..httpClientAdapter = adapter;
        final interceptor = RetryInterceptor(
          dio,
          3,
          10,
          onResetConnection: () => resetCount++,
        );

        final cancelToken = CancelToken()..cancel('caller disposed');
        final options = RequestOptions(
          path: 'https://example.com/already-cancelled',
          cancelToken: cancelToken,
        );
        final err = DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: const SocketException('Connection reset by peer'),
        );
        final handler = _RecordingErrorHandler();

        interceptor.onError(err, handler);

        expect(handler.nextError, same(err));
        expect(handler.rejectedError, isNull);
        expect(handler.resolvedResponse, isNull);
        expect(adapter.attempts, 0);
        expect(resetCount, 0);
        expect(options.extra['_rt'], isNull);
      },
    );

    test(
      'does not retry through Dio pipeline when CancelToken is cancelled before error reaches RetryInterceptor',
      () async {
        var resetCount = 0;
        final cancelToken = CancelToken();
        final adapter = _ScriptedAdapter((options, attempt) {
          cancelToken.cancel('cancelled before onError');
          return Future<ResponseBody>.error(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          );
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(
          RetryInterceptor(
            dio,
            3,
            20,
            onResetConnection: () => resetCount++,
          ),
        );

        await expectLater(
          dio.get<String>(
            'https://example.com/cancel-before-retry',
            cancelToken: cancelToken,
          ),
          throwsA(isA<DioException>()),
        );

        expect(adapter.attempts, 1);
        expect(resetCount, 0);
      },
    );

    test(
      'forwards handler.next(err) when CancelToken is cancelled during the retry backoff timer delay',
      () async {
        final cancelToken = CancelToken();
        final firstAttemptFailed = Completer<void>();
        final adapter = _ScriptedAdapter((options, attempt) async {
          if (attempt == 0) {
            if (!firstAttemptFailed.isCompleted) {
              firstAttemptFailed.complete();
            }
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            );
          }
          return ResponseBody.fromString('duplicate_request', 200);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 3, 60));

        final requestFuture = dio.get<String>(
          'https://example.com/cancel-mid-backoff',
          cancelToken: cancelToken,
        );

        // Wait until attempt 0 fails and the 60ms backoff timer is scheduled.
        await firstAttemptFailed.future;
        await Future<void>.delayed(const Duration(milliseconds: 15));
        cancelToken.cancel('page closed during backoff');

        DioException? caught;
        try {
          await requestFuture;
        } on DioException catch (e) {
          caught = e;
        }

        expect(caught, isNotNull);
        expect(adapter.attempts, 1);
        expect(caught!.requestOptions.extra['_rt'], 1);

        // Confirm no stray second request fires after the original backoff window.
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(adapter.attempts, 1);
      },
    );

    test(
      'stops before second retry when CancelToken is cancelled during second backoff delay',
      () async {
        final cancelToken = CancelToken();
        final secondAttemptFailed = Completer<void>();
        final adapter = _ScriptedAdapter((options, attempt) {
          if (attempt == 1 && !secondAttemptFailed.isCompleted) {
            secondAttemptFailed.complete();
          }
          return Future<ResponseBody>.error(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionTimeout,
            ),
          );
        });
        final dio = Dio()..httpClientAdapter = adapter;
        // 1st backoff = 20ms, 2nd backoff = 40ms.
        dio.interceptors.add(RetryInterceptor(dio, 3, 20));

        final requestFuture = dio.get<String>(
          'https://example.com/cancel-second-backoff',
          cancelToken: cancelToken,
        );

        await secondAttemptFailed.future;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        cancelToken.cancel('cancelled before attempt 2');

        await expectLater(requestFuture, throwsA(isA<DioException>()));
        expect(adapter.attempts, 2);

        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(adapter.attempts, 2);
      },
    );

    test(
      'retries normally and succeeds when CancelToken remains active',
      () async {
        final cancelToken = CancelToken();
        final adapter = _ScriptedAdapter((options, attempt) async {
          if (attempt == 0) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            );
          }
          return ResponseBody.fromString('recovered', 200);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 2, 10));

        final response = await dio.get<String>(
          'https://example.com/active-token',
          cancelToken: cancelToken,
        );

        expect(response.data, 'recovered');
        expect(adapter.attempts, 2);
      },
    );

    test(
      'does not follow 302 redirect when CancelToken is already cancelled',
      () {
        final adapter = _ScriptedAdapter(
          (options, attempt) async => ResponseBody.fromString('redirected', 200),
        );
        final dio = Dio()..httpClientAdapter = adapter;
        final interceptor = RetryInterceptor(dio, 2, 10);

        final cancelToken = CancelToken()..cancel('no redirect');
        final options = RequestOptions(
          path: 'https://example.com/start',
          cancelToken: cancelToken,
        );
        final err = DioException.badResponse(
          statusCode: 302,
          requestOptions: options,
          response: Response<dynamic>(
            requestOptions: options,
            statusCode: 302,
            headers: Headers.fromMap(const {
              'location': ['https://example.com/next'],
            }),
          ),
        );
        final handler = _RecordingErrorHandler();

        interceptor.onError(err, handler);

        expect(handler.nextError, same(err));
        expect(adapter.attempts, 0);
      },
    );
  });
}
