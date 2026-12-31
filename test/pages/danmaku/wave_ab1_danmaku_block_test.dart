import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/models/user/danmaku_rule_adapter.dart';
import 'package:PiliPlus/pages/danmaku/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

SimpleRule _rule(int id, int type, String filter) {
  return SimpleRule.fromJson(<String, dynamic>{
    'id': id,
    'type': type,
    'filter': filter,
  });
}

DanmakuElem _elem({
  required int id,
  required int progressMs,
  required String content,
  String midHash = 'normal_uid_hash',
}) {
  return DanmakuElem(
    id: Int64(id),
    progress: progressMs,
    content: content,
    mode: 1,
    weight: 5,
    color: 0xFFFFFF,
    fontsize: 25,
    midHash: midHash,
  );
}

class _RawRuleFilterPayload {
  const _RawRuleFilterPayload({
    required this.keywords,
    required this.regexPatterns,
    required this.uids,
  });

  final List<String> keywords;
  final List<String> regexPatterns;
  final List<String> uids;
}

/// Writes the exact wire layout of [RuleFilterAdapter] (typeId 12) without
/// sanitizing inputs, simulating corrupted/legacy Hive binary records on disk.
class _RawRuleFilterWriterAdapter extends TypeAdapter<_RawRuleFilterPayload> {
  @override
  final int typeId = 12;

  @override
  _RawRuleFilterPayload read(BinaryReader reader) {
    return _RawRuleFilterPayload(
      keywords: reader.readStringList(),
      regexPatterns: reader.readStringList(),
      uids: reader.readStringList(),
    );
  }

  @override
  void write(BinaryWriter writer, _RawRuleFilterPayload obj) {
    writer
      ..writeStringList(obj.keywords)
      ..writeStringList(obj.regexPatterns)
      ..writeStringList(obj.uids);
  }
}

class _FakePlPlayerController implements PlPlayerController {
  _FakePlPlayerController({
    this.mergeDanmaku = false,
    RuleFilter? filters,
  }) : filters = filters ?? RuleFilter.empty(),
       dataSource = NetworkSource(
         videoSource: 'https://example.com/v.m4s',
         audioSource: null,
       );

  @override
  final bool mergeDanmaku;

  @override
  RuleFilter filters;

  @override
  Set<int> dmState = <int>{};

  @override
  String get midHash => '';

  @override
  DataSource dataSource;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

typedef _GrpcHandler =
    Future<ResponseBody> Function(int cid, int oneBasedSegment);

class _ScriptedGrpcAdapter implements HttpClientAdapter {
  _GrpcHandler? handler;
  final List<(int cid, int seg)> requests = <(int, int)>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final raw = options.data as Uint8List;
    final req = DmSegMobileReq.fromBuffer(GrpcReq.decompressProtobuf(raw));
    final cid = req.oid.toInt();
    final seg = req.segmentIndex.toInt();
    requests.add((cid, seg));
    final fn = handler;
    if (fn == null) {
      return _grpcSuccess(DmSegMobileReply());
    }
    return fn(cid, seg);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _grpcSuccess(DmSegMobileReply reply) {
  return ResponseBody.fromBytes(
    GrpcReq.compressProtobuf(reply.writeToBuffer()),
    200,
    headers: const <String, List<String>>{
      'grpc-status': <String>['0'],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _ScriptedGrpcAdapter adapter;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-ab1-dm-block-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    await GStorage.setting.put(SettingBoxKey.retryCount, 0);

    Request();
    adapter = _ScriptedGrpcAdapter();
    Request.dio.interceptors.clear();
    Request.dio.httpClientAdapter = adapter;
  });

  setUp(() {
    adapter.requests.clear();
    adapter.handler = null;
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('RuleFilter.fromRuleTypeEntries', () {
    test(
      'skips invalid and PCRE-only regex patterns without throwing while preserving valid patterns',
      () {
        final rules = <List<SimpleRule>>[
          <SimpleRule>[_rule(1, 0, 'spoiler')],
          <SimpleRule>[
            _rule(2, 1, '[unclosed'),
            _rule(3, 1, '(?<=bad'),
            _rule(4, 1, '(?!'),
            _rule(5, 1, '(*FAIL)'),
            _rule(6, 1, '/([unclosed/'),
            _rule(7, 1, r'/^ad\d+$/'),
            _rule(8, 1, r'spam.*bot'),
          ],
          <SimpleRule>[_rule(9, 2, 'uid_blocked_1')],
        ];

        final filter = RuleFilter.fromRuleTypeEntries(rules);

        expect(filter.dmFilterString, equals(<String>['spoiler']));
        expect(
          filter.dmRegExp.map((r) => r.pattern).toList(),
          equals(<String>[r'^ad\d+$', r'spam.*bot']),
        );
        expect(filter.dmRegExp.every((r) => !r.isCaseSensitive), isTrue);
        expect(filter.dmUid, equals(<String>{'uid_blocked_1'}));
        expect(filter.count, 4);

        expect(
          filter.remove(_elem(id: 1, progressMs: 100, content: 'AD42')),
          isTrue,
        );
        expect(
          filter.remove(_elem(id: 2, progressMs: 100, content: 'SPAM-x-BOT')),
          isTrue,
        );
        expect(
          filter.remove(_elem(id: 3, progressMs: 100, content: 'a spoiler!')),
          isTrue,
        );
        expect(
          filter.remove(
            _elem(
              id: 4,
              progressMs: 100,
              content: 'harmless',
              midHash: 'uid_blocked_1',
            ),
          ),
          isTrue,
        );
        expect(
          filter.remove(
            _elem(
              id: 5,
              progressMs: 100,
              content: 'normal danmaku',
              midHash: 'normal_uid_hash',
            ),
          ),
          isFalse,
        );
      },
    );

    test(
      'filters out empty strings from keyword, regex, and UID rules so remove() does not wipe all danmaku',
      () {
        final rules = <List<SimpleRule>>[
          <SimpleRule>[
            _rule(1, 0, ''),
            _rule(2, 0, 'blocked_kw'),
            _rule(3, 0, ''),
          ],
          <SimpleRule>[
            _rule(4, 1, ''),
            _rule(5, 1, '//'),
            _rule(6, 1, '/valid_re/'),
          ],
          <SimpleRule>[
            _rule(7, 2, ''),
            _rule(8, 2, 'blocked_uid'),
            _rule(9, 2, ''),
          ],
        ];

        final filter = RuleFilter.fromRuleTypeEntries(rules);

        expect(filter.dmFilterString, equals(<String>['blocked_kw']));
        expect(
          filter.dmRegExp.map((r) => r.pattern).toList(),
          equals(<String>['valid_re']),
        );
        expect(filter.dmUid, equals(<String>{'blocked_uid'}));
        expect(filter.count, 3);

        // Normal danmaku and even empty-field danmaku must not be wiped.
        expect(
          filter.remove(
            _elem(
              id: 10,
              progressMs: 100,
              content: '哈哈哈哈',
              midHash: 'other_uid',
            ),
          ),
          isFalse,
        );
        expect(
          filter.remove(
            _elem(id: 11, progressMs: 100, content: '', midHash: ''),
          ),
          isFalse,
        );

        // Valid rules remain active.
        expect(
          filter.remove(
            _elem(id: 12, progressMs: 100, content: 'contains blocked_kw'),
          ),
          isTrue,
        );
        expect(
          filter.remove(
            _elem(id: 13, progressMs: 100, content: 'VALID_RE match'),
          ),
          isTrue,
        );
        expect(
          filter.remove(
            _elem(
              id: 14,
              progressMs: 100,
              content: 'safe text',
              midHash: 'blocked_uid',
            ),
          ),
          isTrue,
        );

        // All-empty rule entries produce an inert filter with count 0.
        final allEmpty = RuleFilter.fromRuleTypeEntries(<List<SimpleRule>>[
          <SimpleRule>[_rule(20, 0, '')],
          <SimpleRule>[_rule(21, 1, ''), _rule(22, 1, '//')],
          <SimpleRule>[_rule(23, 2, '')],
        ]);
        expect(allEmpty.dmFilterString, isEmpty);
        expect(allEmpty.dmRegExp, isEmpty);
        expect(allEmpty.dmUid, isEmpty);
        expect(allEmpty.count, 0);
        expect(
          allEmpty.remove(_elem(id: 24, progressMs: 100, content: 'anything')),
          isFalse,
        );

        // Direct constructor also strips empty entries.
        final direct = RuleFilter(
          <String>['', 'kw'],
          <RegExp>[RegExp(''), RegExp('re', caseSensitive: false)],
          <String>{'', 'u1'},
        );
        expect(direct.dmFilterString, equals(<String>['kw']));
        expect(
          direct.dmRegExp.map((r) => r.pattern).toList(),
          equals(<String>['re']),
        );
        expect(direct.dmUid, equals(<String>{'u1'}));
        expect(direct.count, 3);
        expect(
          direct.remove(_elem(id: 25, progressMs: 100, content: 'normal')),
          isFalse,
        );
      },
    );
  });

  group('RuleFilterAdapter.read', () {
    test('round-trips valid rules cleanly through Hive binary bytes', () async {
      Hive.registerAdapter(RuleFilterAdapter(), override: true);
      const boxName = 'ab1_rule_filter_roundtrip';

      final original = RuleFilter(
        <String>['kw_one', 'kw_two'],
        <RegExp>[
          RegExp(r'^promo\d+$', caseSensitive: false),
          RegExp('spam_re', caseSensitive: false),
        ],
        <String>{'uid_a', 'uid_b'},
      );

      final writeBox = await Hive.openBox<RuleFilter>(boxName);
      await writeBox.put('rules', original);
      await writeBox.close();

      final readBox = await Hive.openBox<RuleFilter>(boxName);
      addTearDown(readBox.close);

      final restored = readBox.get('rules');
      expect(restored, isNotNull);
      expect(restored!.dmFilterString, equals(<String>['kw_one', 'kw_two']));
      expect(
        restored.dmRegExp.map((r) => r.pattern).toList(),
        equals(<String>[r'^promo\d+$', 'spam_re']),
      );
      expect(restored.dmRegExp.every((r) => !r.isCaseSensitive), isTrue);
      expect(restored.dmUid, equals(<String>{'uid_a', 'uid_b'}));
      expect(restored.count, 6);

      expect(
        restored.remove(_elem(id: 1, progressMs: 100, content: 'PROMO99')),
        isTrue,
      );
      expect(
        restored.remove(_elem(id: 2, progressMs: 100, content: 'has kw_two')),
        isTrue,
      );
      expect(
        restored.remove(
          _elem(id: 3, progressMs: 100, content: 'ok', midHash: 'uid_b'),
        ),
        isTrue,
      );
      expect(
        restored.remove(_elem(id: 4, progressMs: 100, content: 'clean')),
        isFalse,
      );
    });

    test(
      'survives corrupted/invalid regex patterns and empty strings stored in Hive binary bytes',
      () async {
        const boxName = 'ab1_rule_filter_corrupted';

        // Persist raw corrupted Hive binary bytes using typeId 12 wire format.
        Hive.registerAdapter(_RawRuleFilterWriterAdapter(), override: true);
        final rawBox = await Hive.openBox<_RawRuleFilterPayload>(boxName);
        await rawBox.put(
          'mixed',
          const _RawRuleFilterPayload(
            keywords: <String>['', 'ad_word', ''],
            regexPatterns: <String>[
              '',
              '[unclosed',
              '(?<=bad',
              '(?!',
              '(*FAIL)',
              r'^keep\d+$',
              'good_re',
            ],
            uids: <String>['', 'uid_block', ''],
          ),
        );
        await rawBox.put(
          'all_corrupt',
          const _RawRuleFilterPayload(
            keywords: <String>[''],
            regexPatterns: <String>['', '[unclosed', '(?<=bad', '(*FAIL)'],
            uids: <String>[''],
          ),
        );
        await rawBox.close();

        // Reopen with production RuleFilterAdapter and verify resilient decoding.
        Hive.registerAdapter(RuleFilterAdapter(), override: true);
        final readBox = await Hive.openBox<RuleFilter>(boxName);
        addTearDown(readBox.close);

        final mixed = readBox.get('mixed');
        expect(mixed, isNotNull);
        expect(mixed!.dmFilterString, equals(<String>['ad_word']));
        expect(
          mixed.dmRegExp.map((r) => r.pattern).toList(),
          equals(<String>[r'^keep\d+$', 'good_re']),
        );
        expect(mixed.dmUid, equals(<String>{'uid_block'}));
        expect(mixed.count, 4);

        // Must NOT wipe normal danmaku, while keeping valid rules functional.
        expect(
          mixed.remove(
            _elem(
              id: 1,
              progressMs: 100,
              content: 'hello world',
              midHash: 'normal_uid_hash',
            ),
          ),
          isFalse,
        );
        expect(
          mixed.remove(_elem(id: 2, progressMs: 100, content: '', midHash: '')),
          isFalse,
        );
        expect(
          mixed.remove(_elem(id: 3, progressMs: 100, content: 'KEEP123')),
          isTrue,
        );
        expect(
          mixed.remove(_elem(id: 4, progressMs: 100, content: 'has ad_word')),
          isTrue,
        );
        expect(
          mixed.remove(
            _elem(
              id: 5,
              progressMs: 100,
              content: 'ok',
              midHash: 'uid_block',
            ),
          ),
          isTrue,
        );

        final allCorrupt = readBox.get('all_corrupt');
        expect(allCorrupt, isNotNull);
        expect(allCorrupt!.dmFilterString, isEmpty);
        expect(allCorrupt.dmRegExp, isEmpty);
        expect(allCorrupt.dmUid, isEmpty);
        expect(allCorrupt.count, 0);
        expect(
          allCorrupt.remove(
            _elem(id: 6, progressMs: 100, content: 'normal danmaku'),
          ),
          isFalse,
        );
      },
    );
  });

  group('PlDanmakuController UID block & _mergeDanmaku isolation', () {
    test(
      'UID-blocked danmaku does not poison _mergeDanmaku for subsequent unblocked danmaku with identical content',
      () async {
        adapter.handler = (cid, oneBasedSeg) async => _grpcSuccess(
          DmSegMobileReply(
            elems: <DanmakuElem>[
              _elem(
                id: 1,
                progressMs: 1000,
                content: '哈哈哈哈',
                midHash: 'blocked_uid_hash',
              ),
              _elem(
                id: 2,
                progressMs: 1050,
                content: '哈哈哈哈',
                midHash: 'normal_uid_hash',
              ),
            ],
          ),
        );

        final player = _FakePlPlayerController(
          mergeDanmaku: true,
          filters: RuleFilter(
            <String>[],
            <RegExp>[],
            <String>{'blocked_uid_hash'},
          ),
        );
        final controller = PlDanmakuController(7001, player, false);
        addTearDown(controller.dispose);

        await controller.queryDanmaku(0);

        final bucket = controller.getCurrentDanmaku(1000);
        expect(bucket, isNotNull);
        expect(bucket, hasLength(1));
        expect(bucket!.single.id, Int64(2));
        expect(bucket.single.midHash, 'normal_uid_hash');
        expect(bucket.single.content, '哈哈哈哈');
        expect(bucket.single.count, 1);
      },
    );

    test(
      'UID-blocked danmaku in earlier bucket is dropped while later unblocked duplicates still appear and merge cleanly',
      () async {
        adapter.handler = (cid, oneBasedSeg) async => _grpcSuccess(
          DmSegMobileReply(
            elems: <DanmakuElem>[
              _elem(
                id: 10,
                progressMs: 1000,
                content: '哈哈哈哈',
                midHash: 'blocked_uid_hash',
              ),
              _elem(
                id: 11,
                progressMs: 2000,
                content: '哈哈哈哈',
                midHash: 'normal_uid_hash',
              ),
              _elem(
                id: 12,
                progressMs: 2500,
                content: '哈哈哈哈',
                midHash: 'blocked_uid_hash',
              ),
              _elem(
                id: 13,
                progressMs: 3000,
                content: '哈哈哈哈',
                midHash: 'another_normal_uid',
              ),
            ],
          ),
        );

        final player = _FakePlPlayerController(
          mergeDanmaku: true,
          filters: RuleFilter(
            <String>[],
            <RegExp>[],
            <String>{'blocked_uid_hash'},
          ),
        );
        final controller = PlDanmakuController(7002, player, false);
        addTearDown(controller.dispose);

        await controller.queryDanmaku(0);

        // Blocked danmaku at 1000ms must not appear.
        expect(controller.getCurrentDanmaku(1000), isNull);

        // Unblocked danmaku at 2000ms appears and merges ONLY with unblocked #13 (count == 2, not 3 or 4).
        final bucket2000 = controller.getCurrentDanmaku(2000);
        expect(bucket2000, isNotNull);
        expect(bucket2000, hasLength(1));
        expect(bucket2000!.single.id, Int64(11));
        expect(bucket2000.single.midHash, 'normal_uid_hash');
        expect(bucket2000.single.content, '哈哈哈哈');
        expect(bucket2000.single.count, 2);

        // Blocked #12 and merged #13 leave their own buckets empty.
        expect(controller.getCurrentDanmaku(2500), isNull);
        expect(controller.getCurrentDanmaku(3000), isNull);
      },
    );
  });
}
