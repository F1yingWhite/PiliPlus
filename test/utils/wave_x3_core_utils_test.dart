import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:intl/intl.dart' show DateFormat;

class _MockWbiHttpClientAdapter implements HttpClientAdapter {
  _MockWbiHttpClientAdapter(this._handler);

  Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  set handler(Future<ResponseBody> Function(RequestOptions options) next) {
    _handler = next;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _wbiJsonResponse({
  required String imgUrl,
  required String subUrl,
}) {
  return ResponseBody.fromString(
    jsonEncode(<String, dynamic>{
      'code': 0,
      'data': <String, dynamic>{
        'wbi_img': <String, dynamic>{
          'img_url': imgUrl,
          'sub_url': subUrl,
        },
      },
    }),
    200,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  group('Utils.getFileName', () {
    test('extracts filename from normal URL with and without extension', () {
      const url = 'https://i0.hdslb.com/bfs/archive/abc.jpg';
      expect(Utils.getFileName(url), 'abc.jpg');
      expect(Utils.getFileName(url, fileExt: false), 'abc');
    });

    test('ignores slashes inside query string', () {
      const url =
          'https://i0.hdslb.com/bfs/archive/abc.jpg?next=https://other/path/x.png';
      expect(Utils.getFileName(url), 'abc.jpg');
      expect(Utils.getFileName(url, fileExt: false), 'abc');
    });

    test('ignores slashes inside fragment', () {
      const url = 'https://example.com/file.mp4#/route/foo.bar';
      expect(Utils.getFileName(url), 'file.mp4');
      expect(Utils.getFileName(url, fileExt: false), 'file');

      const both = 'https://example.com/dir/video.m4s?a=1/2#frag/3.txt';
      expect(Utils.getFileName(both), 'video.m4s');
      expect(Utils.getFileName(both, fileExt: false), 'video');
    });

    test('handles no extension and trailing slash cleanly', () {
      const noExt = 'https://example.com/path/noext';
      expect(Utils.getFileName(noExt), 'noext');
      expect(Utils.getFileName(noExt, fileExt: false), 'noext');

      const noExtWithQuery = 'https://example.com/path/noext?ref=a.b/c.png';
      expect(Utils.getFileName(noExtWithQuery), 'noext');
      expect(Utils.getFileName(noExtWithQuery, fileExt: false), 'noext');

      const trailingSlash = 'https://example.com/path/';
      expect(Utils.getFileName(trailingSlash), '');
      expect(Utils.getFileName(trailingSlash, fileExt: false), '');

      const trailingSlashQuery = 'https://example.com/path/?next=/other/a.jpg';
      expect(Utils.getFileName(trailingSlashQuery), '');
      expect(Utils.getFileName(trailingSlashQuery, fileExt: false), '');

      expect(Utils.getFileName('plain.jpg'), 'plain.jpg');
      expect(Utils.getFileName('plain.jpg', fileExt: false), 'plain');
      expect(Utils.getFileName(''), '');
    });
  });

  group('IdUtils.matchAvorBv', () {
    test('matches valid av numbers cleanly', () {
      expect(IdUtils.matchAvorBv(input: 'av170001'), (av: 170001, bv: null));
      expect(IdUtils.matchAvorBv(input: 'AV170001'), (av: 170001, bv: null));
      expect(
        IdUtils.matchAvorBv(input: 'https://www.bilibili.com/video/av170001'),
        (av: 170001, bv: null),
      );
    });

    test('does not throw FormatException on overflowing >19-digit av id', () {
      expect(
        () => IdUtils.matchAvorBv(input: 'av9999999999999999999999999'),
        returnsNormally,
      );
      expect(
        IdUtils.matchAvorBv(input: 'av9999999999999999999999999'),
        const (av: null, bv: null),
      );
    });

    test('matches valid BV id and handles empty/null/non-matching input', () {
      expect(
        IdUtils.matchAvorBv(input: 'BV1xx411c7mD'),
        (av: null, bv: 'BV1xx411c7mD'),
      );
      expect(
        IdUtils.matchAvorBv(
          input: 'https://www.bilibili.com/video/BV1xx411c7mD?p=1',
        ),
        (av: null, bv: 'BV1xx411c7mD'),
      );
      expect(IdUtils.matchAvorBv(input: null), const (av: null, bv: null));
      expect(IdUtils.matchAvorBv(input: ''), const (av: null, bv: null));
      expect(
        IdUtils.matchAvorBv(input: 'no video id here'),
        const (av: null, bv: null),
      );
    });
  });

  group('DateFormatUtils.chatFormat', () {
    test('returns empty string for null and zero timestamps', () {
      expect(DateFormatUtils.chatFormat(null), '');
      expect(DateFormatUtils.chatFormat(0), '');
      expect(DateFormatUtils.chatFormat(null, isHistory: true), '');
      expect(DateFormatUtils.chatFormat(0, isHistory: true), '');
    });

    test('formats today, yesterday, and earlier dates accurately', () {
      final now = DateTime.now();

      final today = DateTime(now.year, now.month, now.day, 9, 5);
      final todaySec = today.millisecondsSinceEpoch ~/ 1000;
      expect(DateFormatUtils.chatFormat(todaySec), '09:05');
      expect(DateFormatUtils.chatFormat(todaySec, isHistory: true), '今天 09:05');

      final yesterday = DateTime(now.year, now.month, now.day - 1, 14, 30);
      final yesterdaySec = yesterday.millisecondsSinceEpoch ~/ 1000;
      expect(DateFormatUtils.chatFormat(yesterdaySec), '昨天 14:30');
      expect(
        DateFormatUtils.chatFormat(yesterdaySec, isHistory: true),
        '昨天 14:30',
      );

      final earlierYear = DateTime(2022, 3, 4, 8, 7);
      final earlierYearSec = earlierYear.millisecondsSinceEpoch ~/ 1000;
      expect(DateFormatUtils.chatFormat(earlierYearSec), '2022-03-04 08:07');
      expect(
        DateFormatUtils.chatFormat(earlierYearSec, isHistory: true),
        '2022-03-04 08:07',
      );

      final twoDaysAgo = DateTime(now.year, now.month, now.day - 2, 16, 45);
      if (twoDaysAgo.year == now.year) {
        final twoDaysAgoSec = twoDaysAgo.millisecondsSinceEpoch ~/ 1000;
        expect(
          DateFormatUtils.chatFormat(twoDaysAgoSec),
          DateFormat('yyyy-MM-dd HH:mm').format(twoDaysAgo),
        );
        expect(
          DateFormatUtils.chatFormat(twoDaysAgoSec, isHistory: true),
          DateFormat('MM-dd HH:mm').format(twoDaysAgo),
        );
      }
    });
  });

  group('WbiSign.getWbiKeys', () {
    late Directory tempDir;
    late HttpClientAdapter originalAdapter;
    late Transformer originalTransformer;
    late _MockWbiHttpClientAdapter adapter;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      tempDir = await Directory.systemTemp.createTemp(
        'piliplus_wave_x3_wbi_test_',
      );
      Hive.init(tempDir.path);
      GStorage.regAdapter();
      GStorage.setting = await Hive.openBox('setting');
      GStorage.localCache = await Hive.openBox('localCache');

      await GStorage.setting.putAll(const <String, Object>{
        SettingBoxKey.enableHttp2: false,
        SettingBoxKey.enableSystemProxy: false,
        SettingBoxKey.retryCount: 0,
      });

      Request();
      originalAdapter = Request.dio.httpClientAdapter;
      originalTransformer = Request.dio.transformer;
      Request.dio.transformer = SyncTransformer();
    });

    tearDownAll(() async {
      Request.dio.httpClientAdapter = originalAdapter;
      Request.dio.transformer = originalTransformer;
      await Hive.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    setUp(() async {
      await GStorage.localCache.clear();
      adapter = _MockWbiHttpClientAdapter(
        (_) async => _wbiJsonResponse(
          imgUrl:
              'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png',
          subUrl:
              'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png',
        ),
      );
      Request.dio.httpClientAdapter = adapter;
    });

    tearDown(() {
      Request.dio.httpClientAdapter = originalAdapter;
    });

    test(
      'fetches fresh keys when cache timestamp is yesterday, caches same day, and refetches on subsequent midnight rollover',
      () async {
        const imgKey1 = '7cd084941338484aae1ad9425b84077c';
        const subKey1 = '4932caff0ff746eab6f01bf08b70ac45';
        final expectedKey1 = WbiSign.getMixinKey(imgKey1 + subKey1);

        const imgKey2 = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
        const subKey2 = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
        final expectedKey2 = WbiSign.getMixinKey(imgKey2 + subKey2);
        expect(expectedKey2, isNot(expectedKey1));

        var fetchCount = 0;
        adapter.handler = (_) async {
          fetchCount++;
          if (fetchCount == 1) {
            return _wbiJsonResponse(
              imgUrl:
                  'https://i0.hdslb.com/bfs/wbi/$imgKey1.png?next=https://x/y.jpg',
              subUrl: 'https://i0.hdslb.com/bfs/wbi/$subKey1.png#/frag/z.jpg',
            );
          }
          return _wbiJsonResponse(
            imgUrl: 'https://i0.hdslb.com/bfs/wbi/$imgKey2.png',
            subUrl: 'https://i0.hdslb.com/bfs/wbi/$subKey2.png',
          );
        };

        final yesterdayMs = DateTime.now()
            .subtract(const Duration(days: 1))
            .millisecondsSinceEpoch;

        // Seed yesterday's stale key.
        await GStorage.localCache.putAll(<String, Object>{
          LocalCacheKey.mixinKey: 'stale_yesterday_mixin_key_000000',
          LocalCacheKey.timeStamp: yesterdayMs,
        });

        // 1st call: stale date -> fetches fresh keys (#1).
        final firstKey = await WbiSign.getWbiKeys();
        expect(firstKey, expectedKey1);
        expect(fetchCount, 1);
        expect(adapter.requests, hasLength(1));
        expect(adapter.requests.single.path, Api.userInfo);
        expect(adapter.requests.single.extra['silent'], isTrue);
        expect(GStorage.localCache.get(LocalCacheKey.mixinKey), expectedKey1);

        // Same-day repeat call hits cache without another network request.
        final cachedKey = await WbiSign.getWbiKeys();
        expect(cachedKey, expectedKey1);
        expect(fetchCount, 1);

        // Simulate midnight rollover by mutating cached date back to yesterday.
        await GStorage.localCache.put(LocalCacheKey.timeStamp, yesterdayMs);

        // Subsequent call MUST fetch again (#2), proving _future was cleared on success.
        final secondKey = await WbiSign.getWbiKeys();
        expect(secondKey, expectedKey2);
        expect(fetchCount, 2);
        expect(adapter.requests, hasLength(2));
        expect(GStorage.localCache.get(LocalCacheKey.mixinKey), expectedKey2);
      },
    );

    test(
      'deduplicates concurrent in-flight fetches and clears _future after failure so retry succeeds',
      () async {
        const imgKey = '11111111111111111111111111111111';
        const subKey = '22222222222222222222222222222222';
        final expectedKey = WbiSign.getMixinKey(imgKey + subKey);

        // First attempt returns malformed payload -> returns '' and clears _future.
        adapter.handler = (_) async => ResponseBody.fromString(
          '{"code":-1}',
          200,
          headers: const <String, List<String>>{
            Headers.contentTypeHeader: <String>[Headers.jsonContentType],
          },
        );

        final failedKey = await WbiSign.getWbiKeys();
        expect(failedKey, '');
        expect(adapter.requests, hasLength(1));

        // Reset failure cooldown via invalidate() so immediate retry executes.
        WbiSign.invalidate();

        // Next two concurrent calls must share one in-flight request and succeed.
        final gate = Completer<ResponseBody>();
        adapter.handler = (_) => gate.future;

        final futureA = Future<String>.value(WbiSign.getWbiKeys());
        final futureB = Future<String>.value(WbiSign.getWbiKeys());

        gate.complete(
          _wbiJsonResponse(
            imgUrl: 'https://i0.hdslb.com/bfs/wbi/$imgKey.png',
            subUrl: 'https://i0.hdslb.com/bfs/wbi/$subKey.png',
          ),
        );

        final results = await Future.wait(<Future<String>>[futureA, futureB]);
        expect(results, <String>[expectedKey, expectedKey]);
        expect(adapter.requests, hasLength(2));
      },
    );
  });
}
