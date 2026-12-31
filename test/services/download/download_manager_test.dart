import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/services/download/download_manager.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('download_manager_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('preserves partial file on transient DioException during resume', () async {
    final filePath = '${tempDir.path}/video.m4s';
    File(filePath).writeAsBytesSync(Uint8List.fromList(<int>[1, 2, 3, 4, 5]));

    final dio = Dio()
      ..httpClientAdapter = _MockAdapter((options) async {
        expect(options.headers['range'], 'bytes=5-');
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: const SocketException('Connection reset'),
        );
      });

    Object? doneError;
    final dm = DownloadManager(
      url: 'https://example.com/video.m4s',
      path: filePath,
      onReceiveProgress: null,
      onDone: ([err]) => doneError = err,
      client: dio,
    );
    await dm.task;

    expect(dm.status, DownloadStatus.failDownload);
    expect(doneError, isA<DioException>());
    expect(File(filePath).existsSync(), isTrue);
    expect(File(filePath).lengthSync(), 5);
  });

  test('fails instead of completing when HTTP stream is truncated before contentLength', () async {
    final filePath = '${tempDir.path}/truncated.m4s';
    final dio = Dio()
      ..httpClientAdapter = _MockAdapter((options) async {
        return ResponseBody(
          Stream<Uint8List>.fromIterable(<Uint8List>[
            Uint8List.fromList(<int>[10, 20, 30]),
          ]),
          200,
          headers: <String, List<String>>{
            Headers.contentLengthHeader: <String>['100'],
          },
        );
      });

    Object? doneError;
    final dm = DownloadManager(
      url: 'https://example.com/truncated.m4s',
      path: filePath,
      onReceiveProgress: null,
      onDone: ([err]) => doneError = err,
      client: dio,
    );
    await dm.task;

    expect(dm.status, DownloadStatus.failDownload);
    expect(doneError, isA<StateError>());
    expect(File(filePath).lengthSync(), 3);
  });

  test('completes cleanly when full contentLength is received', () async {
    final filePath = '${tempDir.path}/complete.m4s';
    final dio = Dio()
      ..httpClientAdapter = _MockAdapter((options) async {
        return ResponseBody(
          Stream<Uint8List>.fromIterable(<Uint8List>[
            Uint8List.fromList(<int>[1, 2, 3, 4]),
            Uint8List.fromList(<int>[5, 6]),
          ]),
          200,
          headers: <String, List<String>>{
            Headers.contentLengthHeader: <String>['6'],
          },
        );
      });

    Object? doneError = 'sentinel';
    final dm = DownloadManager(
      url: 'https://example.com/complete.m4s',
      path: filePath,
      onReceiveProgress: null,
      onDone: ([err]) => doneError = err,
      client: dio,
    );
    await dm.task;

    expect(dm.status, DownloadStatus.completed);
    expect(doneError, isNull);
    expect(File(filePath).lengthSync(), 6);
  });
}
