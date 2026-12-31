import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/services/download/download_manager.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:cached_network_image_ce/cached_network_image.dart'
    show DefaultCacheManager;
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as p;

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
  late Directory hiveTempDir;
  late Directory cacheMgrTempDir;

  setUpAll(() async {
    hiveTempDir = await Directory.systemTemp.createTemp('piliplus_v4_hive_');
    cacheMgrTempDir = await Directory.systemTemp.createTemp(
      'piliplus_v4_cache_mgr_',
    );

    Hive.init(hiveTempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.buvid, 'wave-v4-default-buvid');
    Accounts.account = await Hive.openBox<LoginAccount>('account');

    CacheManager.manager = await DefaultCacheManager.init(
      maxNrOfCacheLength: 1024 * 1024,
      cacheDirectoryProvider: () async => cacheMgrTempDir,
    );
  });

  setUp(() async {
    await Accounts.account.clear();
  });

  tearDownAll(() async {
    await CacheManager.manager.dispose();
    await Hive.close();
    if (hiveTempDir.existsSync()) {
      await hiveTempDir.delete(recursive: true);
    }
    if (cacheMgrTempDir.existsSync()) {
      await cacheMgrTempDir.delete(recursive: true);
    }
  });

  group('Wave V4 LoginAccount & AnonymousAccount hardening', () {
    test(
      'LoginAccount.fromJson safely filters out-of-range and non-int AccountType indices',
      () {
        final account = LoginAccount.fromJson(<String, dynamic>{
          'cookies': <String, String>{
            'DedeUserID': '10086',
            'bili_jct': 'csrf-token',
          },
          'accessKey': 'ak-1',
          'refresh': 'rt-1',
          'buvid': 'buvid-1',
          'type': <dynamic>[0, 999, -1],
        });

        expect(account.mid, 10086);
        expect(account.type, <AccountType>{AccountType.main});

        final allInvalid = LoginAccount.fromJson(<String, dynamic>{
          'cookies': <String, String>{'DedeUserID': '10087'},
          'buvid': 'buvid-2',
          'type': <dynamic>[999, -1, -42, 'bad', null],
        });
        expect(allInvalid.type, isEmpty);

        final mixedValid = LoginAccount.fromJson(<String, dynamic>{
          'cookies': <String, String>{'DedeUserID': '10088'},
          'buvid': 'buvid-3',
          'type': <dynamic>[
            AccountType.main.index,
            AccountType.video.index,
            AccountType.values.length,
            -99,
          ],
        });
        expect(
          mixedValid.type,
          <AccountType>{AccountType.main, AccountType.video},
        );
      },
    );

    test(
      'LoginAccount.grpcHeaders refreshes lazily when buvid is updated without throwing',
      () {
        // Updating buvid BEFORE grpcHeaders has ever been materialized must not throw.
        final account = LoginAccount(
          cookieJar: BiliCookieJar.fromJson(const <String, String>{
            'DedeUserID': '20001',
            'bili_jct': 'csrf-20001',
          }),
          accessKey: 'ak-20001',
          refresh: 'rt-20001',
          buvid: 'buvid-initial',
        )..buvid = 'buvid-before-read';
        final headersAfterFirstUpdate = account.grpcHeaders;
        expect(headersAfterFirstUpdate['buvid'], 'buvid-before-read');
        final initialDeviceBin = headersAfterFirstUpdate['x-bili-device-bin'];
        final initialMetaBin = headersAfterFirstUpdate['x-bili-metadata-bin'];

        // Updating buvid AFTER grpcHeaders has been materialized refreshes it in place.
        account.buvid = 'buvid-after-read';
        final headersAfterSecondUpdate = account.grpcHeaders;
        expect(
          identical(headersAfterSecondUpdate, headersAfterFirstUpdate),
          isTrue,
        );
        expect(headersAfterSecondUpdate['buvid'], 'buvid-after-read');
        expect(
          headersAfterSecondUpdate['x-bili-device-bin'],
          isNot(initialDeviceBin),
        );
        expect(
          headersAfterSecondUpdate['x-bili-metadata-bin'],
          isNot(initialMetaBin),
        );

        // Setting the same buvid is a clean no-op.
        account.buvid = 'buvid-after-read';
        expect(account.grpcHeaders['buvid'], 'buvid-after-read');
      },
    );

    test('AnonymousAccount.delete() resets cookies and regenerates fawkes header cleanly', () async {
      final anonymous = AnonymousAccount();
      anonymous.cookieJar.setBuvid3();
      expect(anonymous.cookieJar.toList(), isNotEmpty);

      anonymous.grpcHeaders['x-bili-fawkes-req-bin'] = 'stale-fawkes-sentinel';

      await anonymous.delete();

      expect(anonymous.cookieJar.toList(), isEmpty);
      expect(
        await anonymous.cookieJar.loadForRequest(
          Uri.parse('https://www.bilibili.com'),
        ),
        isEmpty,
      );
      expect(
        anonymous.grpcHeaders['x-bili-fawkes-req-bin'],
        isNot('stale-fawkes-sentinel'),
      );
      expect(anonymous.grpcHeaders['x-bili-fawkes-req-bin'], isNotEmpty);

      // Calling delete() repeatedly remains safe and clean.
      await anonymous.delete();
      expect(anonymous.cookieJar.toList(), isEmpty);
    });
  });

  group('Wave V4 CacheManager.getTotalSizeOfFilesInDir hardening', () {
    late Directory testDir;

    setUp(() async {
      testDir = await Directory.systemTemp.createTemp('piliplus_v4_cache_dir_');
    });

    tearDown(() async {
      if (testDir.existsSync()) {
        await testDir.delete(recursive: true);
      }
    });

    test(
      'returns exact byte total for regular files + nested subdirectories without throwing',
      () async {
        File(p.join(testDir.path, 'root_a.bin')).writeAsBytesSync(
          List<int>.filled(120, 1),
        );
        File(p.join(testDir.path, 'root_b.bin')).writeAsBytesSync(
          List<int>.filled(380, 2),
        );

        final subDir = Directory(p.join(testDir.path, 'nested', 'deep'))
          ..createSync(recursive: true);
        File(p.join(testDir.path, 'nested', 'mid.bin')).writeAsBytesSync(
          List<int>.filled(256, 3),
        );
        File(p.join(subDir.path, 'leaf.bin')).writeAsBytesSync(
          List<int>.filled(1024, 4),
        );

        final total = await CacheManager.getTotalSizeOfFilesInDir(testDir);
        expect(total, 120 + 380 + 256 + 1024);
      },
    );

    test('handles missing directory safely by returning 0 without throwing', () async {
      final missingDir = Directory(p.join(testDir.path, 'does_not_exist'));
      expect(missingDir.existsSync(), isFalse);

      final total = await CacheManager.getTotalSizeOfFilesInDir(missingDir);
      expect(total, 0);
    });
  });

  group('Wave V4 DownloadManager pause flush & cancel status hardening', () {
    late Directory dlTempDir;

    setUp(() async {
      dlTempDir = await Directory.systemTemp.createTemp('piliplus_v4_dl_');
    });

    tearDown(() async {
      if (dlTempDir.existsSync()) {
        await dlTempDir.delete(recursive: true);
      }
    });

    test(
      'pausing mid-stream flushes buffered bytes (< 2 MiB) to disk with zero byte loss',
      () async {
        final filePath = p.join(dlTempDir.path, 'pause_flush.m4s');
        final chunk1 = Uint8List.fromList(
          List<int>.generate(16 * 1024, (i) => i & 0xFF),
        );
        final chunk2 = Uint8List.fromList(
          List<int>.generate(32 * 1024, (i) => (i * 7 + 3) & 0xFF),
        );
        const totalExpectedBytes = 128 * 1024; // 128 KiB (< 2 MiB threshold)
        final deliveredBytes = chunk1.length + chunk2.length;

        final started = Completer<void>();
        final controller = StreamController<Uint8List>();
        addTearDown(() async {
          if (!controller.isClosed) {
            await controller.close();
          }
        });

        final dio = Dio()
          ..httpClientAdapter = _MockAdapter((options) async {
            return ResponseBody(
              controller.stream,
              200,
              headers: <String, List<String>>{
                Headers.contentLengthHeader: <String>['$totalExpectedBytes'],
              },
            );
          });

        Object? doneError;
        final dm = DownloadManager(
          url: 'https://example.com/pause_flush.m4s',
          path: filePath,
          onReceiveProgress: (_, _) {
            if (!started.isCompleted) started.complete();
          },
          onDone: ([err]) => doneError = err,
          client: dio,
        );

        await started.future.timeout(const Duration(seconds: 2));
        // Let synchronous setup after initial onReceiveProgress attach the stream listener.
        await Future<void>.delayed(Duration.zero);
        controller
          ..add(chunk1)
          ..add(chunk2);
        // Allow the stream listener to ingest both buffered chunks into IOSink.
        await Future<void>.delayed(Duration.zero);

        await dm.cancel(isDelete: false);

        expect(dm.status, DownloadStatus.pause);
        expect(doneError, isNotNull);

        final file = File(filePath);
        expect(file.existsSync(), isTrue);
        expect(file.lengthSync(), deliveredBytes);
        expect(file.readAsBytesSync(), <int>[...chunk1, ...chunk2]);
      },
    );

    test(
      'cancelling mid-stream (isDelete: true) never marks status as completed',
      () async {
        final filePath = p.join(dlTempDir.path, 'cancel_mid_stream.m4s');
        final chunk = Uint8List.fromList(
          List<int>.generate(8 * 1024, (i) => (i + 1) & 0xFF),
        );
        const totalExpectedBytes = 64 * 1024;

        final started = Completer<void>();
        final controller = StreamController<Uint8List>();
        addTearDown(() async {
          if (!controller.isClosed) {
            await controller.close();
          }
        });

        final dio = Dio()
          ..httpClientAdapter = _MockAdapter((options) async {
            return ResponseBody(
              controller.stream,
              200,
              headers: <String, List<String>>{
                Headers.contentLengthHeader: <String>['$totalExpectedBytes'],
              },
            );
          });

        Object? doneError;
        final dm = DownloadManager(
          url: 'https://example.com/cancel_mid_stream.m4s',
          path: filePath,
          onReceiveProgress: (_, _) {
            if (!started.isCompleted) started.complete();
          },
          onDone: ([err]) => doneError = err,
          client: dio,
        );

        await started.future.timeout(const Duration(seconds: 2));
        await Future<void>.delayed(Duration.zero);
        controller.add(chunk);
        await Future<void>.delayed(Duration.zero);

        await dm.cancel(isDelete: true);

        expect(dm.status, isNot(DownloadStatus.completed));
        expect(dm.status, DownloadStatus.failDownload);
        expect(doneError, isA<DioException>());
      },
    );
  });
}
