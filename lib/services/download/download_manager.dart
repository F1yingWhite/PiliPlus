import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:dio/dio.dart';

class DownloadManager {
  static const int _flushThresholdBytes = 2 * 1024 * 1024;

  final String url;
  final String path;
  final void Function(int, int)? onReceiveProgress;
  final void Function([Object? error]) onDone;
  final Dio? client;

  DownloadStatus _status = DownloadStatus.downloading;

  DownloadStatus get status => _status;
  final _cancelToken = CancelToken();
  late Future<void> task;

  DownloadManager({
    required this.url,
    required this.path,
    required this.onReceiveProgress,
    required this.onDone,
    this.client,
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

  Future<void> _start() async {
    int received = 0;
    final file = File(path);
    IOSink? sink;
    ResponseBody? unsubscribedBody;
    bool doneCalled = false;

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
      // ignore: avoid_slow_async_io
      if (await file.exists()) {
        received = await file.length();
      } else {
        received = 0;
      }

      final Response<ResponseBody> response;
      try {
        response = await (client ?? Request.http11Dio).get<ResponseBody>(
          url.http2https,
          options: Options(
            headers: {
              'range': 'bytes=$received-',
              'accept-encoding': 'identity',
            },
            responseType: ResponseType.stream,
            validateStatus: (status) =>
                status != null &&
                (status == 416 || (status >= 200 && status < 300)),
          ),
          cancelToken: _cancelToken,
        );
      } catch (e) {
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
        await onError(StateError('empty response body'), delete: received == 0);
        return;
      }

      if (response.statusCode == 416) {
        _discardStream(unsubscribedBody);
        unsubscribedBody = null;
        final total = int.tryParse(
          response.headers.value('content-range')?.split('/').last ?? '',
        );
        if (total == received) {
          _status = DownloadStatus.completed;
          notifyDone();
        } else {
          await onError(StateError('range not satisfiable'), delete: true);
        }
        return;
      }

      if (received > 0 && response.statusCode == 200) {
        // Server ignored the Range header and sent the whole file;
        // appending it would corrupt the download. Restart from scratch.
        received = 0;
      }

      // ignore: avoid_slow_async_io
      if (!await file.exists()) {
        await file.create(recursive: true);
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

      sink = file.openWrite(
        mode: received == 0 ? FileMode.writeOnly : FileMode.writeOnlyAppend,
      );

      final contentLength = data.contentLength >= 0
          ? data.contentLength + received
          : 0;

      // Emit initial progress for both fresh and resumed downloads so
      // progress UI and totalBytes update immediately on resume.
      onReceiveProgress?.call(received, contentLength);

      int? last;
      int bytesSinceFlush = 0;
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
          if (bytesSinceFlush >= _flushThresholdBytes) {
            bytesSinceFlush = 0;
            subscription?.pause();
            pendingWrite = currentSink.flush().then(
              (_) {
                if (!_cancelToken.isCancelled && !streamCompleter.isCompleted) {
                  subscription?.resume();
                }
              },
              onError: (Object e, StackTrace s) {
                unawaited(cancelSubscription());
                completeStream(e, s);
              },
            );
          }
          final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          if (last != now) {
            last = now;
            onReceiveProgress?.call(received, contentLength);
          }
        },
        onError: completeStream,
        onDone: () {
          pendingWrite.then(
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

      try {
        await streamCompleter.future;
      } finally {
        try {
          await cancelSubscription();
        } catch (_) {}
        try {
          await pendingWrite;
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

      if (data.contentLength > 0 && received < contentLength) {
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
      _status = DownloadStatus.completed;
      notifyDone();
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
