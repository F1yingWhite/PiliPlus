import 'dart:async';
import 'dart:io' show HandshakeException, HttpException, SocketException;

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:dio/dio.dart';
import 'package:http2/http2.dart';

class RetryInterceptor extends Interceptor {
  final Dio _client;
  final int _count;
  final int _delay;
  final void Function()? onResetConnection;

  RetryInterceptor(
    this._client,
    this._count,
    this._delay, {
    this.onResetConnection,
  });

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.requestOptions.responseType == ResponseType.stream ||
        err.requestOptions.cancelToken?.isCancelled == true) {
      return handler.next(err);
    }
    if (err.response != null) {
      final options = err.requestOptions;
      if (options.followRedirects && options.maxRedirects > 0) {
        final status = err.response!.statusCode;
        if (status != null && 300 <= status && status < 400) {
          var redirectUrl = err.response!.headers.value('location');
          if (redirectUrl != null) {
            final parsedUri = Uri.tryParse(redirectUrl);
            if (parsedUri == null) {
              return handler.next(err);
            }
            final originalUri = options.uri;
            var uri = parsedUri;
            if (!uri.hasScheme) {
              uri = originalUri.resolveUri(uri);
              redirectUrl = uri.toString();
            }
            if (uri.scheme != 'http' && uri.scheme != 'https') {
              return handler.next(err);
            }
            options
              ..path = redirectUrl
              ..queryParameters = <String, dynamic>{}
              ..maxRedirects = options.maxRedirects - 1;
            if (uri.scheme != originalUri.scheme ||
                uri.host != originalUri.host ||
                uri.port != originalUri.port) {
              options.headers.removeWhere((key, _) {
                final lower = key.toLowerCase();
                return lower == 'cookie' || lower == 'authorization';
              });
            }
            if (status == 303 ||
                ((status == 301 || status == 302) &&
                    options.method.toUpperCase() == 'POST')) {
              options
                ..data = null
                ..method = 'GET';
              options.headers.removeWhere((key, _) {
                final lower = key.toLowerCase();
                return lower == 'content-length' || lower == 'content-type';
              });
            }
            _client
                .fetch(options)
                .then(
                  (i) => handler.resolve(
                    i
                      ..redirects.add(
                        RedirectRecord(status, options.method, uri),
                      )
                      ..isRedirect = true,
                  ),
                )
                .onError<DioException>((error, _) => handler.reject(error))
                .catchError(
                  (Object e, StackTrace s) => handler.reject(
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
      }
      return handler.next(err);
    } else {
      switch (err.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.unknown:
          if (err.requestOptions.data is FormData ||
              err.requestOptions.data is Stream) {
            return handler.next(err);
          }
          final method = err.requestOptions.method.toUpperCase();
          final isIdempotent =
              method == 'GET' || method == 'HEAD' || method == 'OPTIONS';
          if ((err.type == DioExceptionType.sendTimeout ||
                  err.type == DioExceptionType.receiveTimeout ||
                  err.type == DioExceptionType.unknown) &&
              !isIdempotent) {
            return handler.next(err);
          }
          final canRetryTransport =
              err.error is! TransportConnectionException ||
              (PlatformUtils.isOhos && err.requestOptions.method == 'GET');
          if ((err.requestOptions.extra['_rt'] ??= 0) < _count &&
              canRetryTransport // 网络中断, 此时请求可能已经被服务器所接收
              ) {
            if (onResetConnection case final onReset?
                when err.requestOptions.extra['_rt'] == 0 &&
                    (err.type == DioExceptionType.connectionError ||
                        err.type == DioExceptionType.receiveTimeout ||
                        err.error is SocketException ||
                        err.error is HttpException ||
                        err.error is HandshakeException ||
                        err.error is TransportConnectionException)) {
              onReset();
            }
            final cancelToken = err.requestOptions.cancelToken;
            var settled = false;
            late final Timer timer;
            timer = Timer(
              Duration(
                milliseconds: ++err.requestOptions.extra['_rt'] * _delay,
              ),
              () {
                if (settled) return;
                if (cancelToken?.isCancelled == true) {
                  settled = true;
                  handler.next(err);
                  return;
                }
                settled = true;
                _client
                    .fetch(err.requestOptions)
                    .then(handler.resolve)
                    .onError<DioException>((error, _) => handler.reject(error))
                    .catchError(
                      (Object e, StackTrace s) => handler.reject(
                        DioException(
                          requestOptions: err.requestOptions,
                          error: e,
                          stackTrace: s,
                        ),
                      ),
                    );
              },
            );
            cancelToken?.whenCancel.then((_) {
              if (settled) return;
              settled = true;
              timer.cancel();
              handler.next(err);
            });
          } else {
            handler.next(err);
          }
          return;
        default:
          return handler.next(err);
      }
    }
  }

  RetryInterceptor copyWith({
    Dio? client,
    int? count,
    int? delay,
    void Function()? onResetConnection,
  }) => .new(
    client ?? _client,
    count ?? _count,
    delay ?? _delay,
    onResetConnection: onResetConnection ?? this.onResetConnection,
  );
}
