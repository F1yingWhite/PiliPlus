import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/bili_stream/bili_stream_engine.dart';
import 'package:PiliPlus/bili_stream/cdn_accelerator.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:dio/dio.dart';

class DownloadManager {
  static const int _flushThresholdBytes = 2 * 1024 * 1024;
  static const Duration _receiveTimeout = Duration(seconds: 30);

  final String url;
  final String path;
  final void Function(int, int)? onReceiveProgress;
  final void Function(int totalBytes)? onTotalBytes;
  final void Function([Object? error]) onDone;
  final Dio? client;
  final int? expectedTotalBytes;
  final List<String> backupUrls;

  DownloadStatus _status = DownloadStatus.downloading;

  DownloadStatus get status => _status;
  final _cancelToken = CancelToken();
  late Future<void> task;

  DownloadManager({
    required this.url,
    required this.path,
    required this.onReceiveProgress,
    this.onTotalBytes,
    required this.onDone,
    this.client,
    this.expectedTotalBytes,
    this.backupUrls = const [],
  }) {
    task = _start();
  }

  static void _discardStream(ResponseBody? body) {
    if (body == null) return;
    try {
      unawaited(
        body.stream
            .listen((_) {}, onError: (_) {})
            .cancel()
            .catchError((_) {}),
      );
    } catch (_) {}
  }

  static int? _parseContentRangeTotal(String? contentRange) {
    if (contentRange == null) return null;
    final slash = contentRange.lastIndexOf('/');
    if (slash < 0 || slash + 1 >= contentRange.length) return null;
    final total = int.tryParse(contentRange.substring(slash + 1).trim());
    return (total != null && total > 0) ? total : null;
  }

  static bool _isRetryableError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.cancel) return false;
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.connectionError:
          return true;
        case DioExceptionType.badResponse:
          final status = error.response?.statusCode;
          return status != null &&
              (status == 403 ||
                  status == 408 ||
                  status == 429 ||
                  (status >= 500 && status < 600));
        case DioExceptionType.unknown:
          return error.error is! FileSystemException;
        case DioExceptionType.badCertificate:
        case DioExceptionType.cancel:
        case DioExceptionType.transformTimeout:
          return false;
      }
    }
    return error is SocketException ||
        error is HttpException ||
        error is TimeoutException ||
        error is HandshakeException;
  }

  Future<void> _start() async {
    int received = 0;
    final file = File(path);
    IOSink? sink;
    ResponseBody? unsubscribedBody;
    bool doneCalled = false;
    int? reportedTotalBytes;

    void notifyTotalBytes(int total) {
      if (total > 0 && reportedTotalBytes != total) {
        reportedTotalBytes = total;
        onTotalBytes?.call(total);
      }
    }

    void notifyDone([Object? error]) {
      if (doneCalled) return;
      doneCalled = true;
      if (error == null) {
        onDone();
      } else {
        onDone(error);
      }
    }

    Future<void> closeSink({bool flush = false}) async {
      final currentSink = sink;
      if (currentSink == null) return;
      sink = null;
      if (flush) {
        try {
          await currentSink.flush();
        } catch (_) {}
      }
      try {
        await currentSink.close();
      } catch (_) {}
    }

    Future<void> onError(Object e, {bool delete = false}) async {
      await closeSink(flush: _status == DownloadStatus.pause);
      if (_status == DownloadStatus.downloading) {
        _status = DownloadStatus.failDownload;
        // ignore: avoid_slow_async_io
        if (delete && await file.exists()) {
          await file.tryDel();
        }
      }
      notifyDone(e);
    }

    try {
      final candidates = <String>[];
      final seenUrls = <String>{};
      for (final raw in [url, ...backupUrls]) {
        if (raw.isEmpty) continue;
        final normalized = raw.http2https;
        if (seenUrls.add(normalized)) {
          candidates.add(normalized);
        }
      }
      if (candidates.isEmpty) {
        await onError(StateError('empty download url'), delete: false);
        return;
      }

      int? effectiveExpectedTotalBytes =
          (expectedTotalBytes != null && expectedTotalBytes! > 0)
          ? expectedTotalBytes
          : null;
      var candidateIndex = 0;
      var restartedFromZero = false;

      while (candidateIndex < candidates.length) {
        final candidateUrl = candidates[candidateIndex];
        final hasNextCandidate = candidateIndex + 1 < candidates.length;

        if (_cancelToken.isCancelled) {
          await onError(
            _cancelToken.cancelError ??
                DioException.requestCancelled(
                  requestOptions: RequestOptions(path: candidateUrl),
                  reason: null,
                ),
          );
          return;
        }

        // ignore: avoid_slow_async_io
        if (await file.exists()) {
          received = await file.length();
        } else {
          received = 0;
        }

        final isGrpc = BiliStreamEngine.isGrpcStreamUrl(candidateUrl);
        final (userAgent, referer) = playerHeaders(isGrpc);
        final headers = <String, dynamic>{
          'range': 'bytes=$received-',
          'accept-encoding': 'identity',
          'user-agent': userAgent,
          'referer': ?referer,
        };

        final Response<ResponseBody> response;
        try {
          response = await (client ?? Request.http11Dio).get<ResponseBody>(
            candidateUrl,
            options: Options(
              headers: headers,
              extra: const {'account': NoAccount(), 'silent': true},
              receiveTimeout: _receiveTimeout,
              responseType: ResponseType.stream,
              validateStatus: (status) =>
                  status != null &&
                  (status == 416 || (status >= 200 && status < 300)),
            ),
            cancelToken: _cancelToken,
          );
        } catch (e) {
          if (e is DioException && e.response?.data is ResponseBody) {
            _discardStream(e.response!.data as ResponseBody);
          }
          if (!_cancelToken.isCancelled &&
              _isRetryableError(e) &&
              hasNextCandidate) {
            if (client == null) {
              CdnAccelerator.instance.recordHostFailure(candidateUrl);
            }
            candidateIndex++;
            continue;
          }
          // Preserve partial downloads on transient errors so resuming
          // never wipes hundreds of MB of already-downloaded bytes.
          await onError(e, delete: received == 0);
          return;
        }

        unsubscribedBody = response.data;

        if (_cancelToken.isCancelled) {
          _discardStream(unsubscribedBody);
          unsubscribedBody = null;
          await onError(
            _cancelToken.cancelError ??
                DioException.requestCancelled(
                  requestOptions: response.requestOptions,
                  reason: null,
                ),
          );
          return;
        }

        final data = response.data;
        if (data == null) {
          if (!_cancelToken.isCancelled && hasNextCandidate) {
            if (client == null) {
              CdnAccelerator.instance.recordHostFailure(candidateUrl);
            }
            candidateIndex++;
            continue;
          }
          await onError(
            StateError('empty response body'),
            delete: received == 0,
          );
          return;
        }

        if (response.statusCode == 416) {
          _discardStream(unsubscribedBody);
          unsubscribedBody = null;
          final total = _parseContentRangeTotal(
            response.headers.value('content-range'),
          );
          final matchesExpected =
              effectiveExpectedTotalBytes == null ||
              total == effectiveExpectedTotalBytes;
          if (total != null &&
              total > 0 &&
              total == received &&
              matchesExpected) {
            notifyTotalBytes(total);
            onReceiveProgress?.call(received, total);
            _status = DownloadStatus.completed;
            notifyDone();
            return;
          }
          if (!restartedFromZero) {
            await closeSink(flush: false);
            // ignore: avoid_slow_async_io
            if (await file.exists()) {
              await file.tryDel();
            }
            received = 0;
            effectiveExpectedTotalBytes = null;
            restartedFromZero = true;
            continue;
          }
          await onError(StateError('range not satisfiable'), delete: true);
          return;
        }

        final rangeTotal = response.statusCode == 206
            ? _parseContentRangeTotal(response.headers.value('content-range'))
            : null;

        if (received > 0 && response.statusCode == 200) {
          // Server ignored the Range header and sent the whole file;
          // appending it would corrupt the download. Restart from scratch.
          received = 0;
          effectiveExpectedTotalBytes = null;
        } else if (received > 0 && response.statusCode == 206) {
          final contentRange = response.headers.value('content-range');
          final badRangeStart =
              contentRange != null &&
              !contentRange.trim().toLowerCase().startsWith('bytes $received-');
          final responseTotal =
              rangeTotal ??
              (data.contentLength >= 0 ? data.contentLength + received : null);
          final mismatchedTotal =
              effectiveExpectedTotalBytes != null &&
              effectiveExpectedTotalBytes > 0 &&
              responseTotal != null &&
              responseTotal != effectiveExpectedTotalBytes;
          if (badRangeStart || mismatchedTotal) {
            _discardStream(unsubscribedBody);
            unsubscribedBody = null;
            if (!restartedFromZero) {
              await closeSink(flush: false);
              // ignore: avoid_slow_async_io
              if (await file.exists()) {
                await file.tryDel();
              }
              received = 0;
              effectiveExpectedTotalBytes = null;
              restartedFromZero = true;
              continue;
            }
            await onError(
              StateError(
                badRangeStart
                    ? 'unexpected content-range: $contentRange'
                    : 'content-range total mismatch: expected $effectiveExpectedTotalBytes, got $responseTotal',
              ),
              delete: mismatchedTotal,
            );
            return;
          }
          if (effectiveExpectedTotalBytes == null &&
              responseTotal != null &&
              responseTotal > 0) {
            effectiveExpectedTotalBytes = responseTotal;
          }
        }

        if (received > 0) {
          // ignore: avoid_slow_async_io
          final exists = await file.exists();
          final currentLength = exists ? await file.length() : -1;
          if (!exists || currentLength != received) {
            _discardStream(unsubscribedBody);
            unsubscribedBody = null;
            await onError(
              StateError(
                'partial file mismatch before append: expected $received, got $currentLength',
              ),
              delete: false,
            );
            return;
          }
        } else {
          // ignore: avoid_slow_async_io
          if (!await file.exists()) {
            await file.create(recursive: true);
          }
        }

        if (_cancelToken.isCancelled) {
          _discardStream(unsubscribedBody);
          unsubscribedBody = null;
          await onError(
            _cancelToken.cancelError ??
                DioException.requestCancelled(
                  requestOptions: response.requestOptions,
                  reason: null,
                ),
          );
          return;
        }

        final contentLength = data.contentLength >= 0
            ? data.contentLength + received
            : (rangeTotal ?? 0);
        if (received == 0 && contentLength > 0) {
          effectiveExpectedTotalBytes = contentLength;
        }
        if (contentLength > 0) {
          notifyTotalBytes(contentLength);
        }

        // Emit initial progress for both fresh and resumed downloads so
        // progress UI and totalBytes update immediately on resume.
        onReceiveProgress?.call(received, contentLength);

        int? last;
        int bytesSinceFlush = 0;
        bool isFlushing = false;
        bool isPausedForFlush = false;
        final streamCompleter = Completer<void>();
        StreamSubscription<List<int>>? subscription;
        Future<void> pendingWrite = Future<void>.value();
        var subscriptionCancelled = false;

        Future<void> cancelSubscription() {
          if (subscriptionCancelled) return Future<void>.value();
          subscriptionCancelled = true;
          return subscription?.cancel() ?? Future<void>.value();
        }

        void completeStream([Object? error, StackTrace? stackTrace]) {
          if (streamCompleter.isCompleted) return;
          if (error != null) {
            streamCompleter.completeError(error, stackTrace);
          } else {
            streamCompleter.complete();
          }
        }

        sink = file.openWrite(
          mode: received == 0 ? FileMode.writeOnly : FileMode.writeOnlyAppend,
        );
        unawaited(
          sink!.done.then(
            (_) {},
            onError: (Object e, StackTrace s) {
              unawaited(cancelSubscription());
              completeStream(e, s);
            },
          ),
        );

        Future<void> waitAllPendingWrites() async {
          while (true) {
            final current = pendingWrite;
            await current;
            if (identical(current, pendingWrite)) break;
          }
        }

        void triggerFlush(IOSink currentSink) {
          if (isFlushing ||
              _cancelToken.isCancelled ||
              streamCompleter.isCompleted) {
            return;
          }
          isFlushing = true;
          bytesSinceFlush = 0;
          if (!isPausedForFlush) {
            isPausedForFlush = true;
            subscription?.pause();
          }
          pendingWrite = currentSink
              .flush()
              .then(
                (_) {},
                onError: (Object e, StackTrace s) {
                  unawaited(cancelSubscription());
                  completeStream(e, s);
                },
              )
              .whenComplete(() {
                isFlushing = false;
                if (_cancelToken.isCancelled || streamCompleter.isCompleted) {
                  return;
                }
                final activeSink = sink;
                if (bytesSinceFlush >= _flushThresholdBytes &&
                    activeSink != null) {
                  triggerFlush(activeSink);
                } else if (isPausedForFlush) {
                  isPausedForFlush = false;
                  subscription?.resume();
                }
              });
        }

        unsubscribedBody = null;
        subscription = data.stream.listen(
          (chunk) {
            if (_cancelToken.isCancelled || streamCompleter.isCompleted) {
              return;
            }
            final currentSink = sink;
            if (currentSink == null) return;
            try {
              currentSink.add(chunk);
            } catch (e, s) {
              unawaited(cancelSubscription());
              completeStream(e, s);
              return;
            }
            received += chunk.length;
            bytesSinceFlush += chunk.length;
            if (!isFlushing && bytesSinceFlush >= _flushThresholdBytes) {
              triggerFlush(currentSink);
            }
            final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
            if (last != now) {
              last = now;
              onReceiveProgress?.call(received, contentLength);
            }
          },
          onError: completeStream,
          onDone: () {
            waitAllPendingWrites().then(
              (_) => completeStream(),
              onError: completeStream,
            );
          },
          cancelOnError: true,
        );

        unawaited(
          _cancelToken.whenCancel.then((cancelError) async {
            if (streamCompleter.isCompleted) return;
            try {
              await cancelSubscription();
            } catch (_) {}
            completeStream(cancelError);
          }),
        );

        Object? streamError;
        try {
          await streamCompleter.future;
        } catch (e) {
          streamError = e;
        } finally {
          try {
            await cancelSubscription();
          } catch (_) {}
          try {
            await waitAllPendingWrites();
          } catch (_) {}
        }

        if (_cancelToken.isCancelled) {
          await onError(
            _cancelToken.cancelError ??
                DioException.requestCancelled(
                  requestOptions: response.requestOptions,
                  reason: null,
                ),
          );
          return;
        }

        if (streamError != null) {
          if (_isRetryableError(streamError) && hasNextCandidate) {
            await closeSink(flush: true);
            if (client == null) {
              CdnAccelerator.instance.recordHostFailure(candidateUrl);
            }
            candidateIndex++;
            continue;
          }
          await onError(streamError, delete: received == 0);
          return;
        }

        if (contentLength > 0 && received < contentLength) {
          if (hasNextCandidate) {
            await closeSink(flush: true);
            if (client == null) {
              CdnAccelerator.instance.recordHostFailure(candidateUrl);
            }
            candidateIndex++;
            continue;
          }
          await onError(
            StateError('incomplete download: $received/$contentLength'),
          );
          return;
        }

        final finalSink = sink!;
        await finalSink.flush();
        sink = null;
        await finalSink.close();
        if (_cancelToken.isCancelled) {
          await onError(
            _cancelToken.cancelError ??
                DioException.requestCancelled(
                  requestOptions: response.requestOptions,
                  reason: null,
                ),
          );
          return;
        }
        if (received > 0) {
          final finalTotal = contentLength > 0 ? contentLength : received;
          notifyTotalBytes(finalTotal);
          onReceiveProgress?.call(
            received,
            finalTotal,
          );
        }
        _status = DownloadStatus.completed;
        notifyDone();
        return;
      }
    } catch (e) {
      await onError(e);
    } finally {
      _discardStream(unsubscribedBody);
      unsubscribedBody = null;
      await closeSink(flush: _status == DownloadStatus.pause);
    }
  }

  Future<void> cancel({required bool isDelete}) {
    if (!isDelete && _status == DownloadStatus.downloading) {
      _status = DownloadStatus.pause;
    }
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel();
    }
    return task;
  }
}
