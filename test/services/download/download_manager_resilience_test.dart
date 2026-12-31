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
    tempDir = await Directory.systemTemp.createTemp(
      'download_manager_resilience_test_',
    );
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Wave M1 non-Dio errors & IOSink cleanup', () {
    test(
      'handles StateError thrown from response stream, marks failDownload, and unlocks file',
      () async {
        final filePath = '${tempDir.path}/stream_state_error.m4s';
        Stream<Uint8List> failingStream() async* {
          yield Uint8List.fromList(const <int>[1, 2, 3, 4]);
          throw StateError('unexpected stream state failure');
        }

        final dio = Dio()
          ..httpClientAdapter = _MockAdapter((options) async {
            return ResponseBody(
              failingStream(),
              200,
              headers: <String, List<String>>{
                Headers.contentLengthHeader: <String>['1024'],
              },
            );
          });

        var doneCalls = 0;
        Object? doneError;
        final dm = DownloadManager(
          url: 'https://example.com/stream_state_error.m4s',
          path: filePath,
          onReceiveProgress: null,
          onDone: ([err]) {
            doneCalls++;
            doneError = err;
          },
          client: dio,
        );

        await dm.task;

        expect(dm.status, DownloadStatus.failDownload);
        expect(doneCalls, 1);
        expect(doneError, isA<StateError>());

        // IOSink must be closed so the file is immediately writable and
        // deletable on Windows without sharing violations.
        final file = File(filePath);
        expect(file.existsSync(), isTrue);
        file.writeAsBytesSync(const <int>[9, 8, 7]);
        expect(file.readAsBytesSync(), const <int>[9, 8, 7]);
        file.deleteSync();
        expect(file.existsSync(), isFalse);
      },
    );

    test(
      'handles SocketException thrown from response stream and closes IOSink',
      () async {
        final filePath = '${tempDir.path}/stream_socket_error.m4s';
        Stream<Uint8List> failingStream() async* {
          yield Uint8List.fromList(const <int>[11, 22, 33]);
          throw const SocketException('Peer reset connection mid-stream');
        }

        final dio = Dio()
          ..httpClientAdapter = _MockAdapter((options) async {
            return ResponseBody(
              failingStream(),
              200,
              headers: <String, List<String>>{
                Headers.contentLengthHeader: <String>['512'],
              },
            );
          });

        var doneCalls = 0;
        Object? doneError;
        final dm = DownloadManager(
          url: 'https://example.com/stream_socket_error.m4s',
          path: filePath,
          onReceiveProgress: null,
          onDone: ([err]) {
            doneCalls++;
            doneError = err;
          },
          client: dio,
        );

        await dm.task;

        expect(dm.status, DownloadStatus.failDownload);
        expect(doneCalls, 1);
        expect(doneError, isA<SocketException>());

        final file = File(filePath);
        expect(file.existsSync(), isTrue);
        file.writeAsBytesSync(const <int>[42]);
        expect(file.readAsBytesSync(), const <int>[42]);
        file.deleteSync();
        expect(file.existsSync(), isFalse);
      },
    );

    test(
      'handles null response body on fresh download, invokes onDone(StateError), and deletes empty file',
      () async {
        final filePath = '${tempDir.path}/null_body_fresh.m4s';
        final dio = Dio()
          ..httpClientAdapter = _MockAdapter(
            (_) async => throw StateError('network must not be called'),
          );
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response<ResponseBody>(
                  requestOptions: options,
                  statusCode: 200,
                ),
              );
            },
          ),
        );

        var doneCalls = 0;
        Object? doneError;
        final dm = DownloadManager(
          url: 'https://example.com/null_body_fresh.m4s',
          path: filePath,
          onReceiveProgress: null,
          onDone: ([err]) {
            doneCalls++;
            doneError = err;
          },
          client: dio,
        );
        await dm.task;

        expect(dm.status, DownloadStatus.failDownload);
        expect(doneCalls, 1);
        expect(doneError, isA<StateError>());
        // Fresh download with null body deletes the newly created 0-byte file
        // after closing the IOSink cleanly.
        expect(File(filePath).existsSync(), isFalse);
      },
    );

    test(
      'handles null response body on resumed download while preserving and unlocking partial file',
      () async {
        final filePath = '${tempDir.path}/null_body_resumed.m4s';
        File(filePath).writeAsBytesSync(const <int>[10, 20, 30, 40]);

        final dio = Dio()
          ..httpClientAdapter = _MockAdapter(
            (_) async => throw StateError('network must not be called'),
          );
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response<ResponseBody>(
                  requestOptions: options,
                  statusCode: 206,
                ),
              );
            },
          ),
        );

        var doneCalls = 0;
        Object? doneError;
        final dm = DownloadManager(
          url: 'https://example.com/null_body_resumed.m4s',
          path: filePath,
          onReceiveProgress: null,
          onDone: ([err]) {
            doneCalls++;
            doneError = err;
          },
          client: dio,
        );
        await dm.task;

        expect(dm.status, DownloadStatus.failDownload);
        expect(doneCalls, 1);
        expect(doneError, isA<StateError>());

        final file = File(filePath);
        expect(file.existsSync(), isTrue);
        expect(file.readAsBytesSync(), const <int>[10, 20, 30, 40]);
        // Verify sink was closed and file is immediately unlocked on Windows.
        file.writeAsBytesSync(const <int>[99]);
        expect(file.readAsBytesSync(), const <int>[99]);
        file.deleteSync();
        expect(file.existsSync(), isFalse);
      },
    );
  });

  group('Wave M1 periodic flush for large multi-chunk streams', () {
    test(
      'flushes >2 MiB multi-chunk stream cleanly with exact byte count and matching content',
      () async {
        final filePath = '${tempDir.path}/large_stream.m4s';
        const chunkSize = 512 * 1024; // 512 KiB
        const fullChunks = 5; // 2.5 MiB > 2 MiB _flushThresholdBytes
        const tailSize = 12345;
        const totalBytes = fullChunks * chunkSize + tailSize;

        final chunks = <Uint8List>[
          for (var c = 0; c < fullChunks; c++)
            Uint8List.fromList(
              List<int>.generate(
                chunkSize,
                (i) => (c * 37 + i) & 0xff,
                growable: false,
              ),
            ),
          Uint8List.fromList(
            List<int>.generate(
              tailSize,
              (i) => (0xa5 + i * 3) & 0xff,
              growable: false,
            ),
          ),
        ];

        final dio = Dio()
          ..httpClientAdapter = _MockAdapter((options) async {
            return ResponseBody(
              Stream<Uint8List>.fromIterable(chunks),
              200,
              headers: <String, List<String>>{
                Headers.contentLengthHeader: <String>['$totalBytes'],
              },
            );
          });

        final progressEvents = <(int, int)>[];
        Object? doneError = 'sentinel';
        final dm = DownloadManager(
          url: 'https://example.com/large_stream.m4s',
          path: filePath,
          onReceiveProgress: (received, total) {
            progressEvents.add((received, total));
          },
          onDone: ([err]) => doneError = err,
          client: dio,
        );
        await dm.task;

        expect(dm.status, DownloadStatus.completed);
        expect(doneError, isNull);
        expect(progressEvents, isNotEmpty);
        expect(progressEvents.first, (0, totalBytes));

        final file = File(filePath);
        expect(file.existsSync(), isTrue);
        expect(file.lengthSync(), totalBytes);

        final actualBytes = file.readAsBytesSync();
        expect(actualBytes.length, totalBytes);

        var offset = 0;
        for (final chunk in chunks) {
          for (var i = 0; i < chunk.length; i++) {
            if (actualBytes[offset + i] != chunk[i]) {
              fail(
                'Byte mismatch at offset ${offset + i}: '
                'expected ${chunk[i]}, got ${actualBytes[offset + i]}',
              );
            }
          }
          offset += chunk.length;
        }
      },
    );
  });

  group('Wave M1 resumed download initial progress emission', () {
    test(
      'emits initial onReceiveProgress(received, contentLength) immediately on resume before chunks arrive',
      () async {
        final filePath = '${tempDir.path}/resume_progress.m4s';
        final existingBytes = Uint8List.fromList(
          List<int>.generate(128, (i) => i),
        );
        final remainingBytes = Uint8List.fromList(
          List<int>.generate(64, (i) => 128 + i),
        );
        File(filePath).writeAsBytesSync(existingBytes);

        final streamController = StreamController<Uint8List>();
        addTearDown(() async {
          if (!streamController.isClosed) {
            await streamController.close();
          }
        });
        String? capturedRangeHeader;
        final dio = Dio()
          ..httpClientAdapter = _MockAdapter((options) async {
            capturedRangeHeader = options.headers['range'] as String?;
            return ResponseBody(
              streamController.stream,
              206,
              headers: <String, List<String>>{
                Headers.contentLengthHeader: <String>[
                  '${remainingBytes.length}',
                ],
              },
            );
          });

        final progressEvents = <(int, int)>[];
        final firstProgressCompleter = Completer<void>();
        Object? doneError = 'sentinel';

        final dm = DownloadManager(
          url: 'https://example.com/resume_progress.m4s',
          path: filePath,
          onReceiveProgress: (received, total) {
            progressEvents.add((received, total));
            if (!firstProgressCompleter.isCompleted) {
              firstProgressCompleter.complete();
            }
          },
          onDone: ([err]) => doneError = err,
          client: dio,
        );

        // Wait for the immediate initial progress callback BEFORE feeding any
        // resumed chunks into the response stream.
        await firstProgressCompleter.future.timeout(const Duration(seconds: 2));

        expect(capturedRangeHeader, 'bytes=128-');
        expect(progressEvents, hasLength(1));
        expect(progressEvents.first, (128, 192));

        // Now deliver the remaining bytes in two chunks and finish cleanly.
        streamController
          ..add(remainingBytes.sublist(0, 32))
          ..add(remainingBytes.sublist(32));
        await streamController.close();
        await dm.task;

        expect(dm.status, DownloadStatus.completed);
        expect(doneError, isNull);
        final actual = File(filePath).readAsBytesSync();
        expect(actual.length, 192);
        expect(actual, <int>[...existingBytes, ...remainingBytes]);
      },
    );

    test(
      'restarts from zero cleanly when server ignores Range and responds with 200',
      () async {
        final filePath = '${tempDir.path}/resume_200_restart.m4s';
        File(filePath).writeAsBytesSync(const <int>[99, 98, 97]);

        final fullPayload = Uint8List.fromList(const <int>[1, 2, 3, 4, 5, 6]);
        final dio = Dio()
          ..httpClientAdapter = _MockAdapter((options) async {
            expect(options.headers['range'], 'bytes=3-');
            return ResponseBody(
              Stream<Uint8List>.value(fullPayload),
              200,
              headers: <String, List<String>>{
                Headers.contentLengthHeader: <String>['${fullPayload.length}'],
              },
            );
          });

        final progressEvents = <(int, int)>[];
        Object? doneError = 'sentinel';
        final dm = DownloadManager(
          url: 'https://example.com/resume_200_restart.m4s',
          path: filePath,
          onReceiveProgress: (received, total) {
            progressEvents.add((received, total));
          },
          onDone: ([err]) => doneError = err,
          client: dio,
        );
        await dm.task;

        expect(dm.status, DownloadStatus.completed);
        expect(doneError, isNull);
        expect(progressEvents.first, (0, 6));
        expect(File(filePath).readAsBytesSync(), fullPayload);
      },
    );
  });
}
