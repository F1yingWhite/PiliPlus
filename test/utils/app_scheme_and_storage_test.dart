import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter({required this.handler});

  Future<ResponseBody> Function(RequestOptions options) handler;
  int fetchCount = 0;
  final List<String> requestedPaths = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    fetchCount++;
    requestedPaths.add(options.path);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  late Directory tempDir;
  late HttpClientAdapter originalAdapter;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-scheme-storage-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'test-buvid-value',
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
    });
    // Initialize Request singleton once with deterministic non-HTTP/2 config,
    // and swap out its adapter during AnonymousAccount network-isolation tests.
    Request();
    originalAdapter = Request.dio.httpClientAdapter;
  });

  tearDownAll(() async {
    Request.dio.httpClientAdapter = originalAdapter;
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  group('PiliScheme malformed URI safety', () {
    test(
      'routePush returns false cleanly for invalid/truncated bilibili://comment URIs',
      () async {
        const malformedComments = <String>[
          'bilibili://comment/1',
          'bilibili://comment/detail/1',
          'bilibili://comment/detail/1/2',
          'bilibili://comment/detail/abc/123/456',
          'bilibili://comment/detail/1/123/notanumber',
          'bilibili://comment/detail/1/notanumber/456',
          'bilibili://comment/msg_fold/1/2',
          'bilibili://comment/msg_fold/11/22222/33333',
        ];

        for (final raw in malformedComments) {
          final result = await PiliScheme.routePush(
            Uri.parse(raw),
            selfHandle: true,
          );
          expect(result, isFalse, reason: 'Expected false for $raw');
        }
      },
    );

    test(
      'routePush returns false cleanly for non-numeric and overflowing video/live/space/pgc URIs',
      () async {
        const malformedUris = <String>[
          'bilibili://video/notanumber',
          'bilibili://video/99999999999999999999999999999',
          'bilibili://live/abc',
          'bilibili://live/99999999999999999999999999999',
          'bilibili://space/xyz',
          'bilibili://pgc/season/ep/abc',
          'bilibili://pgc/season/ep/99999999999999999999999999999',
          'bilibili://bangumi/invalid',
          'bilibili://article/abc',
          'bilibili://album/abc',
          'bilibili://medialist/abc',
          'bilibili://cheese/abc',
          'bilibili://music/playlist/abc',
          'bilibili://unknown/path',
        ];

        for (final raw in malformedUris) {
          final result = await PiliScheme.routePush(
            Uri.parse(raw),
            selfHandle: true,
          );
          expect(result, isFalse, reason: 'Expected false for $raw');
        }
      },
    );

    test(
      'routePushFromUrl returns false cleanly for empty, malformed, and invalid HTTP URLs',
      () async {
        const malformedUrls = <String>[
          '',
          '   ',
          'http://[::1:bad',
          'bilibili://[::bad]/video/1',
          '://broken',
          'http://example.com:notaport/path',
          'https://example.com/unrelated',
          'https://live.bilibili.com/notanumber',
          'https://space.bilibili.com/abc',
          'https://www.bilibili.com/video/invalid',
          'https://www.bilibili.com/audio/au99999999999999999999999999999',
        ];

        for (final raw in malformedUrls) {
          final result = await PiliScheme.routePushFromUrl(
            raw,
            selfHandle: true,
          );
          expect(result, isFalse, reason: 'Expected false for "$raw"');
        }
      },
    );
  });

  group('AnonymousAccount initialization & idempotency', () {
    late _FakeHttpClientAdapter fakeAdapter;

    setUp(() {
      fakeAdapter = _FakeHttpClientAdapter(
        handler: (_) async => _jsonResponse(const <String, dynamic>{
          'code': 0,
          'data': <String, dynamic>{
            'b_3': 'MOCK_BUVID3_VALUE',
            'b_4': 'MOCK_BUVID4_VALUE',
          },
        }),
      );
      Request.dio.httpClientAdapter = fakeAdapter;
    });

    tearDown(() async {
      await AnonymousAccount().delete();
      Request.dio.httpClientAdapter = originalAdapter;
    });

    test('constructor does not fire network calls synchronously', () {
      final anon1 = AnonymousAccount();
      final anon2 = AnonymousAccount();

      expect(identical(anon1, anon2), isTrue);
      expect(anon1.isLogin, isFalse);
      expect(anon1.mid, 0);
      expect(anon1.csrf, '');
      expect(anon1.cookieJar.toJson(), isEmpty);
      expect(fakeAdapter.fetchCount, 0);
    });

    test('ensureBuvidInitialized is idempotent and populates cookies once', () async {
      final fetched = Completer<void>();
      fakeAdapter.handler = (_) async {
        if (!fetched.isCompleted) fetched.complete();
        return _jsonResponse(const <String, dynamic>{
          'code': 0,
          'data': <String, dynamic>{
            'b_3': 'MOCK_BUVID3_VALUE',
            'b_4': 'MOCK_BUVID4_VALUE',
          },
        });
      };

      final anon = AnonymousAccount()
        ..ensureBuvidInitialized()
        ..ensureBuvidInitialized()
        ..ensureBuvidInitialized();

      await fetched.future;
      // Allow Dio response stream + _getBuvid() continuation to finish writing cookies.
      for (var i = 0; i < 20 && anon.cookieJar.toJson().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      expect(fakeAdapter.fetchCount, 1);
      expect(fakeAdapter.requestedPaths, ['/x/frontend/finger/spi']);
      final cookies = anon.cookieJar.toJson();
      expect(cookies['buvid3'], 'MOCK_BUVID3_VALUE');
      expect(cookies['buvid4'], 'MOCK_BUVID4_VALUE');
      expect(cookies['b_nut'], isNotEmpty);

      // Subsequent calls after completion remain no-ops.
      anon.ensureBuvidInitialized();
      await Future<void>.delayed(Duration.zero);
      expect(fakeAdapter.fetchCount, 1);
    });

    test(
      'ensureBuvidInitialized falls back to local buvid3 on API failure and stays idempotent',
      () async {
        final fetched = Completer<void>();
        fakeAdapter.handler = (_) async {
          if (!fetched.isCompleted) fetched.complete();
          return _jsonResponse(const <String, dynamic>{
            'code': -412,
            'message': 'blocked',
          });
        };

        final anon = AnonymousAccount()
          ..ensureBuvidInitialized()
          ..ensureBuvidInitialized();

        await fetched.future;
        for (var i = 0; i < 20 && anon.cookieJar.toJson().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }

        expect(fakeAdapter.fetchCount, 1);
        final cookies = anon.cookieJar.toJson();
        expect(cookies['buvid3'], isNotNull);
        expect(cookies['buvid3'], isNotEmpty);
      },
    );
  });

  group('LoginAccount safe csrf and mid extraction', () {
    test('returns empty csrf and zero mid when cookieJar is empty', () {
      final account = LoginAccount(
        cookieJar: DefaultCookieJar(),
        buvid: 'test-buvid',
      );

      expect(account.csrf, '');
      expect(account.mid, 0);
      expect(account.headers['x-bili-mid'], '');
      expect(account.cookieJar.toJson(), isEmpty);
      expect(account.cookieJar.toList(), isEmpty);
    });

    test('returns empty csrf and zero mid when cookies are missing or malformed', () {
      final malformedCases = <Map<String, String>>[
        const <String, String>{},
        const <String, String>{'DedeUserID': ''},
        const <String, String>{'DedeUserID': 'not_a_number'},
        const <String, String>{'DedeUserID': '99999999999999999999999999999'},
      ];

      for (final cookies in malformedCases) {
        final account = LoginAccount(
          cookieJar: BiliCookieJar.fromJson(cookies),
          buvid: 'test-buvid',
        );
        expect(account.csrf, '');
        expect(account.mid, 0);
      }
    });

    test('extracts valid mid and csrf and preserves fields across JSON round-trip', () {
      final account = LoginAccount(
        cookieJar: BiliCookieJar.fromJson(const <String, String>{
          'DedeUserID': '123456',
          'bili_jct': 'valid_csrf_token',
        }),
        accessKey: 'ak',
        refresh: 'rk',
        type: {AccountType.main, AccountType.video},
        buvid: 'buvid-roundtrip',
        expiresIn: 1700000000,
      );

      expect(account.mid, 123456);
      expect(account.csrf, 'valid_csrf_token');
      expect(account.headers['x-bili-mid'], '123456');

      final restored = LoginAccount.fromJson(account.toJson());
      expect(restored.mid, 123456);
      expect(restored.csrf, 'valid_csrf_token');
      expect(restored.accessKey, 'ak');
      expect(restored.refresh, 'rk');
      expect(restored.buvid, 'buvid-roundtrip');
      expect(restored.type, {AccountType.main, AccountType.video});
      expect(restored.expiresIn, 1700000000);
    });
  });

  group('GStorage deferred box safety', () {
    test('historyWord and watchProgress proxies operate crash-free and attach to Hive', () async {
      final historyProxy = GStorage.historyWord;
      expect(historyProxy.get('missing', defaultValue: 'fallback'), 'fallback');

      await historyProxy.put('query_1', 'piliplus');
      final openedHistory = await GStorage.ensureHistoryWordBox();
      expect(openedHistory, isNotNull);
      expect(GStorage.historyWord.get('query_1'), 'piliplus');

      final progressBox = await GStorage.ensureWatchProgressBox();
      expect(progressBox, isNotNull);
      await GStorage.watchProgress.putAll(const <String, int>{
        '5': 500,
        '100': 10000,
        '20': 2000,
      });
      // _intStrDescKeyComparator orders numeric strings descending by length/value.
      expect(GStorage.watchProgress.keys.toList(), ['100', '20', '5']);
      expect(GStorage.watchProgress.get('100'), 10000);
    });
  });
}
