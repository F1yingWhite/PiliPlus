import 'dart:convert' show utf8;
import 'dart:io' show Directory, File;

import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:crypto/crypto.dart' show md5;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

String _expectedWRid(Map<String, Object> params, String mixinKey) {
  final chrFilter = RegExp(r"[!\'\(\)\*]");
  final keys = params.keys.where((k) => k != 'w_rid').toList()..sort();
  final query = keys
      .map(
        (k) =>
            '${Uri.encodeComponent(k)}=${Uri.encodeComponent(params[k].toString().replaceAll(chrFilter, ''))}',
      )
      .join('&');
  return md5.convert(utf8.encode(query + mixinKey)).toString();
}

void main() {
  group('WbiSign', () {
    test(
      'getMixinKey matches official Bilibili Wbi reference vector and produces 32 chars',
      () {
        const imgKey = '7cd084941338484aae1ad9425b84077c';
        const subKey = '4932caff0ff746eab6f01bf08b70ac45';

        final mixinKey = WbiSign.getMixinKey(imgKey + subKey);
        expect(mixinKey, hasLength(32));
        expect(mixinKey, 'ea1db124af3c7062474693fa704f4ff8');
      },
    );

    test(
      'encWbi sets integer wts and computes deterministic MD5 w_rid',
      () {
        const mixinKey = 'ea1db124af3c7062474693fa704f4ff8';
        final beforeSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final params = <String, Object>{
          'foo': '114',
          'bar': '514',
          'baz': 1919810,
        };

        WbiSign.encWbi(params, mixinKey);
        final afterSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;

        expect(params['wts'], isA<int>());
        final wts = params['wts']! as int;
        expect(wts, greaterThanOrEqualTo(beforeSec));
        expect(wts, lessThanOrEqualTo(afterSec));
        expect(params['w_rid'], _expectedWRid(params, mixinKey));
        expect((params['w_rid']! as String).length, 32);
      },
    );

    test('encWbi sorts keys alphabetically regardless of insertion order', () {
      const mixinKey = 'ea1db124af3c7062474693fa704f4ff8';
      final paramsA = <String, Object>{'z': '1', 'a': '2', 'm': '3'};
      final paramsB = <String, Object>{'a': '2', 'm': '3', 'z': '1'};

      WbiSign.encWbi(paramsA, mixinKey);
      WbiSign.encWbi(paramsB, mixinKey);

      expect(paramsA['w_rid'], _expectedWRid(paramsA, mixinKey));
      expect(paramsB['w_rid'], _expectedWRid(paramsB, mixinKey));

      // When both calls land in the same epoch second, signatures are identical.
      if (paramsA['wts'] == paramsB['wts']) {
        expect(paramsA['w_rid'], paramsB['w_rid']);
      }
    });

    test(
      "encWbi strips special characters !'()* from values before hashing",
      () {
        const mixinKey = 'ea1db124af3c7062474693fa704f4ff8';
        final dirty = <String, Object>{
          'keyword': "hello!'()*world",
          'mid': 12345,
        };

        WbiSign.encWbi(dirty, mixinKey);

        final wts = dirty['wts']! as int;
        final expectedQuery = 'keyword=helloworld&mid=12345&wts=$wts';
        final expectedMd5 = md5
            .convert(utf8.encode(expectedQuery + mixinKey))
            .toString();

        expect(dirty['w_rid'], expectedMd5);
      },
    );

    test(
      'encWbi URL-encodes spaces/CJK characters and works with empty mixinKey',
      () {
        final params = <String, Object>{
          'q': '哔哩 哔哩&a=1',
        };

        WbiSign.encWbi(params, '');

        final wts = params['wts']! as int;
        final encodedValue = Uri.encodeComponent('哔哩 哔哩&a=1');
        final expectedMd5 = md5
            .convert(utf8.encode('q=$encodedValue&wts=$wts'))
            .toString();

        expect(params['w_rid'], expectedMd5);
      },
    );
  });

  group('Size formatting (num.formatSize) & CacheManager directory sizing', () {
    test(
      'formatSize covers zero, negative, B, K, M, G, T, P boundaries and upper cap',
      () {
        expect(0.formatSize, '0.00B');
        expect((-1).formatSize, '0.00B');
        expect((-1024).formatSize, '0.00B');
        expect(double.nan.formatSize, '0.00B');
        expect(double.infinity.formatSize, '0.00B');
        expect(1.formatSize, '1.00B');
        expect(512.formatSize, '512.00B');
        expect(1023.formatSize, '1023.00B');

        expect(1024.formatSize, '1.00K');
        expect(1536.formatSize, '1.50K');
        expect((1024 * 1024).formatSize, '1.00M');
        expect((2.5 * 1024 * 1024).formatSize, '2.50M');
        expect((1024 * 1024 * 1024).formatSize, '1.00G');

        const tb = 1024 * 1024 * 1024 * 1024;
        const pb = tb * 1024;
        expect(tb.formatSize, '1.00T');
        expect(pb.formatSize, '1.00P');
        // Exceeding PB must stay in unit 'P' rather than throwing RangeError.
        expect((pb * 2048).formatSize, '2048.00P');
      },
    );

    group('CacheManager.getTotalSizeOfFilesInDir', () {
      late Directory tempDir;

      setUp(() async {
        tempDir = await Directory.systemTemp.createTemp('piliplus_cache_test_');
      });

      tearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      test('returns 0 for an empty directory and sums file byte lengths', () async {
        expect(await CacheManager.getTotalSizeOfFilesInDir(tempDir), 0);

        await File(p.join(tempDir.path, 'a.bin')).writeAsBytes(List<int>.filled(128, 1));
        await File(p.join(tempDir.path, 'b.bin')).writeAsBytes(List<int>.filled(384, 2));

        final total = await CacheManager.getTotalSizeOfFilesInDir(tempDir);
        expect(total, 512);
        expect(total.formatSize, '512.00B');
      });
    });
  });

  group('DurationUtils', () {
    test('formatDuration handles null, zero, seconds, minutes, hours, and doubles', () {
      expect(DurationUtils.formatDuration(null), '00:00');
      expect(DurationUtils.formatDuration(0), '00:00');
      expect(DurationUtils.formatDuration(5), '00:05');
      expect(DurationUtils.formatDuration(59), '00:59');
      expect(DurationUtils.formatDuration(60), '01:00');
      expect(DurationUtils.formatDuration(125), '02:05');
      expect(DurationUtils.formatDuration(3599), '59:59');
      expect(DurationUtils.formatDuration(3600), '01:00:00');
      expect(DurationUtils.formatDuration(3661), '01:01:01');
      expect(DurationUtils.formatDuration(65.25), '01:05.250');
    });

    test('parseDuration parses SS, MM:SS, HH:MM:SS, full-width colons, and empty input', () {
      expect(DurationUtils.parseDuration(null), 0);
      expect(DurationUtils.parseDuration(''), 0);
      expect(DurationUtils.parseDuration('45'), 45);
      expect(DurationUtils.parseDuration('02:05'), 125);
      expect(DurationUtils.parseDuration('01:02:03'), 3723);
      expect(DurationUtils.parseDuration('01：02：03'), 3723);

      for (final sec in const <int>[0, 9, 60, 125, 3600, 7384]) {
        expect(
          DurationUtils.parseDuration(DurationUtils.formatDuration(sec)),
          sec,
        );
      }
    });

    test('formatTimeDuration and formatDurationBetween format human-readable spans', () {
      expect(DurationUtils.formatTimeDuration(Duration.zero), '');
      expect(
        DurationUtils.formatTimeDuration(const Duration(minutes: 45)),
        '45分钟',
      );
      expect(
        DurationUtils.formatTimeDuration(const Duration(hours: 2, minutes: 30)),
        '2小时30分钟',
      );
      expect(
        DurationUtils.formatTimeDuration(
          const Duration(days: 365 + 60 + 5, hours: 3, minutes: 10),
        ),
        '1年2月5天3小时10分钟',
      );
      expect(
        DurationUtils.formatDurationBetween(1000, 1000 + 90 * 60 * 1000),
        '1小时30分钟',
      );
    });
  });
}
