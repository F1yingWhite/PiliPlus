import 'dart:async';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:PiliPlus/grpc/grpc_req.dart';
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

class _ThrowingFetchDio with DioMixin implements Dio {
  _ThrowingFetchDio(this._errorToThrow);

  final Object _errorToThrow;
  int fetchCalls = 0;

  @override
  BaseOptions get options => BaseOptions();

  @override
  Future<Response<T>> fetch<T>(RequestOptions requestOptions) {
    fetchCalls++;
    return Future<Response<T>>.error(_errorToThrow);
  }
}

Uint8List _buildGrpcFrame({
  required int compressedFlag,
  required Uint8List payload,
  int? declaredLength,
}) {
  final length = declaredLength ?? payload.length;
  final frame = Uint8List(5 + payload.length);
  frame[0] = compressedFlag;
  ByteData.sublistView(frame, 1, 5).setUint32(0, length, Endian.big);
  frame.setAll(5, payload);
  return frame;
}

void main() {
  group('GrpcReq.decompressProtobuf', () {
    test('returns empty Uint8List(0) for empty input', () {
      final result = GrpcReq.decompressProtobuf(Uint8List(0));
      expect(result, isA<Uint8List>());
      expect(result, isEmpty);
    });

    test('throws FormatException for truncated header (< 5 bytes)', () {
      for (final length in const <int>[1, 2, 3, 4]) {
        expect(
          () => GrpcReq.decompressProtobuf(Uint8List(length)),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('Truncated gRPC frame header'),
            ),
          ),
        );
      }
    });

    test('throws FormatException for truncated payload (5 + length > data.length)', () {
      final shortPayload = _buildGrpcFrame(
        compressedFlag: 0,
        payload: Uint8List.fromList(const <int>[1, 2, 3]),
        declaredLength: 10,
      );
      expect(
        () => GrpcReq.decompressProtobuf(shortPayload),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Truncated gRPC frame payload'),
          ),
        ),
      );

      // Verify unsigned 32-bit big-endian length (0xFFFFFFFF) does not wrap negative.
      final maxUint32Header = _buildGrpcFrame(
        compressedFlag: 0,
        payload: Uint8List(0),
        declaredLength: 0xFFFFFFFF,
      );
      expect(
        () => GrpcReq.decompressProtobuf(maxUint32Header),
        throwsA(isA<FormatException>()),
      );
    });

    test('returns exact payload bytes for valid uncompressed frame (flag = 0)', () {
      final payload = Uint8List.fromList(const <int>[0x08, 0x96, 0x01, 0x12, 0x03, 0x61, 0x62, 0x63]);
      final frame = _buildGrpcFrame(compressedFlag: 0, payload: payload);

      final decoded = GrpcReq.decompressProtobuf(frame);
      expect(decoded, isA<Uint8List>());
      expect(decoded, orderedEquals(payload));

      // Empty uncompressed payload (declared length = 0) should also succeed.
      final emptyFrame = _buildGrpcFrame(compressedFlag: 0, payload: Uint8List(0));
      expect(GrpcReq.decompressProtobuf(emptyFrame), isEmpty);
    });

    test('decompresses valid gzip-compressed frame (flag = 1) to exact Uint8List bytes', () {
      final original = Uint8List.fromList(
        List<int>.generate(128, (i) => (i * 13 + 7) & 0xFF),
      );
      final compressedPayload = Uint8List.fromList(gzip.encode(original));
      final frame = _buildGrpcFrame(
        compressedFlag: 1,
        payload: compressedPayload,
      );

      final decoded = GrpcReq.decompressProtobuf(frame);
      expect(decoded, isA<Uint8List>());
      expect(decoded, orderedEquals(original));
    });
  });

  group('RetryInterceptor Wave R3 hardening', () {
    test(
      'cancelling CancelToken during 2000ms retry backoff rejects immediately (< 200ms) without hanging or double-settling',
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
          return ResponseBody.fromString('should_not_retry', 200);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 3, 2000));

        final requestFuture = dio.get<String>(
          'https://example.com/slow-backoff',
          cancelToken: cancelToken,
        );

        await firstAttemptFailed.future;
        // Allow RetryInterceptor.onError to schedule the 2000ms timer and hook whenCancel.
        await Future<void>.delayed(const Duration(milliseconds: 15));

        final stopwatch = Stopwatch()..start();
        cancelToken.cancel('user navigated away');

        DioException? caught;
        try {
          await requestFuture.timeout(const Duration(milliseconds: 500));
        } on DioException catch (e) {
          caught = e;
        } finally {
          stopwatch.stop();
        }

        expect(caught, isNotNull);
        expect(stopwatch.elapsedMilliseconds, lessThan(200));
        expect(adapter.attempts, 1);
      },
    );

    test(
      'malformed Location redirect header rejects cleanly without hanging',
      () async {
        final adapter = _ScriptedAdapter((options, attempt) async {
          return ResponseBody.fromString(
            '',
            302,
            headers: const <String, List<String>>{
              'location': <String>['http://[::1'],
            },
          );
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 2, 10));

        await expectLater(
          dio
              .get<String>(
                'https://example.com/bad-redirect',
                options: Options(followRedirects: true, maxRedirects: 3),
              )
              .timeout(const Duration(milliseconds: 500)),
          throwsA(
            isA<DioException>().having(
              (e) => e.response?.statusCode,
              'statusCode',
              302,
            ),
          ),
        );
        expect(adapter.attempts, 1);
      },
    );

    test(
      '302 response without Location header rejects cleanly without hanging',
      () async {
        final adapter = _ScriptedAdapter((options, attempt) async {
          return ResponseBody.fromString('', 302);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 2, 10));

        await expectLater(
          dio
              .get<String>(
                'https://example.com/no-location',
                options: Options(followRedirects: true, maxRedirects: 3),
              )
              .timeout(const Duration(milliseconds: 500)),
          throwsA(
            isA<DioException>().having(
              (e) => e.response?.statusCode,
              'statusCode',
              302,
            ),
          ),
        );
        expect(adapter.attempts, 1);
      },
    );

    test(
      'non-DioException thrown during retry fetch rejects cleanly instead of hanging',
      () async {
        // 1) Direct non-DioException from inner _client.fetch exercises .catchError on retry path.
        final throwingClient = _ThrowingFetchDio(StateError('retry boom'));
        final outerAdapter = _ScriptedAdapter(
          (options, attempt) => Future<ResponseBody>.error(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          ),
        );
        final outerDio = Dio()..httpClientAdapter = outerAdapter;
        outerDio.interceptors.add(RetryInterceptor(throwingClient, 2, 10));

        await expectLater(
          outerDio
              .get<String>('https://example.com/retry-non-dio-error')
              .timeout(const Duration(milliseconds: 500)),
          throwsA(
            isA<DioException>().having(
              (e) => e.error,
              'error',
              isA<StateError>().having(
                (s) => s.message,
                'message',
                'retry boom',
              ),
            ),
          ),
        );
        expect(outerAdapter.attempts, 1);
        expect(throwingClient.fetchCalls, 1);

        // 2) Real Dio + custom HttpClientAdapter throwing StateError on retry attempt.
        final adapter = _ScriptedAdapter((options, attempt) {
          if (attempt == 0) {
            return Future<ResponseBody>.error(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
          }
          return Future<ResponseBody>.error(
            StateError('adapter retry state error'),
          );
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 1, 10));

        await expectLater(
          dio
              .get<String>('https://example.com/adapter-retry-error')
              .timeout(const Duration(milliseconds: 500)),
          throwsA(
            isA<DioException>().having(
              (e) => e.error,
              'error',
              isA<StateError>(),
            ),
          ),
        );
        expect(adapter.attempts, 2);
      },
    );

    test(
      'non-DioException thrown during 302 redirect fetch rejects cleanly instead of hanging',
      () async {
        // 1) Direct non-DioException from inner _client.fetch exercises .catchError on redirect path.
        final throwingClient = _ThrowingFetchDio(StateError('redirect boom'));
        final outerAdapter = _ScriptedAdapter((options, attempt) async {
          return ResponseBody.fromString(
            '',
            302,
            headers: const <String, List<String>>{
              'location': <String>['https://example.com/target'],
            },
          );
        });
        final outerDio = Dio()..httpClientAdapter = outerAdapter;
        outerDio.interceptors.add(RetryInterceptor(throwingClient, 2, 10));

        await expectLater(
          outerDio
              .get<String>(
                'https://example.com/redirect-non-dio-error',
                options: Options(followRedirects: true, maxRedirects: 3),
              )
              .timeout(const Duration(milliseconds: 500)),
          throwsA(
            isA<DioException>().having(
              (e) => e.error,
              'error',
              isA<StateError>().having(
                (s) => s.message,
                'message',
                'redirect boom',
              ),
            ),
          ),
        );
        expect(outerAdapter.attempts, 1);
        expect(throwingClient.fetchCalls, 1);

        // 2) Real Dio + custom HttpClientAdapter throwing StateError on redirected target.
        final adapter = _ScriptedAdapter((options, attempt) async {
          if (attempt == 0) {
            return ResponseBody.fromString(
              '',
              302,
              headers: const <String, List<String>>{
                'location': <String>['https://example.com/redirect-target'],
              },
            );
          }
          throw StateError('adapter redirect state error');
        });
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 0, 10));

        await expectLater(
          dio
              .get<String>(
                'https://example.com/adapter-redirect-error',
                options: Options(followRedirects: true, maxRedirects: 3),
              )
              .timeout(const Duration(milliseconds: 500)),
          throwsA(
            isA<DioException>().having(
              (e) => e.error,
              'error',
              isA<StateError>(),
            ),
          ),
        );
        expect(adapter.attempts, 2);
      },
    );
  });
}
