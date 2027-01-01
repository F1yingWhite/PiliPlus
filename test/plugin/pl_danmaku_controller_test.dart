import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/pages/danmaku/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

class _FakeFileSource implements FileSource {
  _FakeFileSource(this.dir);

  @override
  final String dir;

  @override
  bool get isMp4 => false;

  @override
  String get videoSource => 'video.m4s';

  @override
  String? get audioSource => null;
}

class _FakePlPlayerController implements PlPlayerController {
  _FakePlPlayerController({
    this.mergeDanmaku = false,
    RuleFilter? filters,
    DataSource? dataSource,
  }) : filters = filters ?? RuleFilter.empty(),
       dataSource =
           dataSource ??
           NetworkSource(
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

ResponseBody _grpcFailure() {
  return ResponseBody.fromBytes(
    Uint8List(0),
    200,
    headers: const <String, List<String>>{
      'grpc-status': <String>['2'],
    },
  );
}

DanmakuElem _elem({
  required int id,
  required int progressMs,
  required String content,
  String midHash = 'user1',
}) {
  return DanmakuElem(
    id: Int64(id),
    progress: progressMs,
    content: content,
    midHash: midHash,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _ScriptedGrpcAdapter adapter;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-danmaku-test-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    await GStorage.setting.put(SettingBoxKey.retryCount, 0);

    // Initialize Request singleton once and swap its Dio adapter.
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

  group('PlDanmakuController LRU cache, dedup, and generation guard', () {
    test('evicts least-recently-used segment beyond 4-segment cache limit', () async {
      adapter.handler = (cid, oneBasedSeg) async {
        final seg = oneBasedSeg - 1;
        return _grpcSuccess(
          DmSegMobileReply(
            elems: <DanmakuElem>[
              _elem(
                id: oneBasedSeg,
                progressMs: seg * DmUtils.segLength + 1000,
                content: 'seg-$seg',
              ),
            ],
          ),
        );
      };

      final player = _FakePlPlayerController();
      final controller = PlDanmakuController(100, player, false);
      addTearDown(controller.dispose);

      // Load segments 0, 1, 2, 3 (fills 4-segment LRU).
      for (var seg = 0; seg < 4; seg++) {
        await controller.queryDanmaku(seg);
      }
      expect(adapter.requests, <(int, int)>[
        (100, 1),
        (100, 2),
        (100, 3),
        (100, 4),
      ]);

      // Touch segment 0 so segment 1 becomes the least-recently-used entry.
      final seg0 = controller.getCurrentDanmaku(1000);
      expect(seg0?.single.content, 'seg-0');

      // Loading segment 4 must evict segment 1 (not segment 0).
      await controller.queryDanmaku(4);
      expect(adapter.requests.length, 5);

      // Segments 0, 2, 3, 4 remain cached without issuing new gRPC requests.
      expect(
        controller.getCurrentDanmaku(0 * DmUtils.segLength + 1000)?.single.content,
        'seg-0',
      );
      expect(
        controller.getCurrentDanmaku(2 * DmUtils.segLength + 1000)?.single.content,
        'seg-2',
      );
      expect(
        controller.getCurrentDanmaku(3 * DmUtils.segLength + 1000)?.single.content,
        'seg-3',
      );
      expect(
        controller.getCurrentDanmaku(4 * DmUtils.segLength + 1000)?.single.content,
        'seg-4',
      );
      expect(adapter.requests.length, 5);

      // Segment 1 was evicted: getCurrentDanmaku returns null and triggers a re-fetch.
      final refetchCompleter = Completer<void>();
      final prevHandler = adapter.handler!;
      adapter.handler = (cid, oneBasedSeg) async {
        final res = await prevHandler(cid, oneBasedSeg);
        if (oneBasedSeg == 2 && !refetchCompleter.isCompleted) {
          refetchCompleter.complete();
        }
        return res;
      };

      expect(
        controller.getCurrentDanmaku(1 * DmUtils.segLength + 1000),
        isNull,
      );
      await refetchCompleter.future;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(adapter.requests.last, (100, 2));
      expect(
        controller.getCurrentDanmaku(1 * DmUtils.segLength + 1000)?.single.content,
        'seg-1',
      );
    });

    test('deduplicates concurrent and repeated requests for the same segment', () async {
      final gate = Completer<void>();
      adapter.handler = (cid, oneBasedSeg) async {
        await gate.future;
        return _grpcSuccess(
          DmSegMobileReply(
            elems: <DanmakuElem>[
              _elem(id: 1, progressMs: 2000, content: 'dedup'),
            ],
          ),
        );
      };

      final controller = PlDanmakuController(
        200,
        _FakePlPlayerController(),
        false,
      );
      addTearDown(controller.dispose);

      // Trigger two overlapping queries for segment 0.
      final f1 = controller.queryDanmaku(0);
      final f2 = controller.queryDanmaku(0);
      gate.complete();
      await Future.wait(<Future<void>>[f1, f2]);

      // Subsequent query for already-loaded segment 0 is also skipped.
      await controller.queryDanmaku(0);

      expect(adapter.requests, <(int, int)>[(200, 1)]);
      expect(controller.getCurrentDanmaku(2000)?.single.content, 'dedup');
    });

    test('throttles immediate retry after failed gRPC response and clears backoff on reset()', () async {
      var attempt = 0;
      adapter.handler = (cid, oneBasedSeg) async {
        attempt++;
        if (attempt == 1) {
          return _grpcFailure();
        }
        return _grpcSuccess(
          DmSegMobileReply(
            elems: <DanmakuElem>[
              _elem(id: 10, progressMs: 500, content: 'recovered'),
            ],
          ),
        );
      };

      final controller = PlDanmakuController(
        300,
        _FakePlPlayerController(),
        false,
      );
      addTearDown(controller.dispose);

      // Initial failure arms the 15s per-segment _retryAfter backoff.
      await controller.queryDanmaku(0);
      expect(adapter.requests, hasLength(1));

      // Immediate retries via queryDanmaku() and getCurrentDanmaku() are throttled
      // to prevent 10Hz gRPC retry storms during playback polling.
      await controller.queryDanmaku(0);
      expect(controller.getCurrentDanmaku(500), isNull);
      expect(adapter.requests, hasLength(1));

      // reset() clears _retryAfter so subsequent reload succeeds immediately.
      controller.reset(300);
      await controller.queryDanmaku(0);
      expect(adapter.requests, hasLength(2));
      expect(controller.getCurrentDanmaku(500)?.single.content, 'recovered');
    });

    test(
      '_gen guard drops stale in-flight responses after rapid reset() / seek',
      () async {
        final staleGate = Completer<void>();
        adapter.handler = (cid, oneBasedSeg) async {
          if (cid == 100) {
            await staleGate.future;
            return _grpcSuccess(
              DmSegMobileReply(
                state: 1,
                elems: <DanmakuElem>[
                  _elem(id: 1, progressMs: 1000, content: 'stale-cid-100'),
                ],
              ),
            );
          }
          return _grpcSuccess(
            DmSegMobileReply(
              elems: <DanmakuElem>[
                _elem(id: 2, progressMs: 1000, content: 'fresh-cid-200'),
              ],
            ),
          );
        };

        final player = _FakePlPlayerController();
        final controller = PlDanmakuController(100, player, false);
        addTearDown(controller.dispose);

        // Start query for cid=100, then reset rapidly to cid=200 before reply arrives.
        final staleFuture = controller.queryDanmaku(0);
        controller.reset(200);
        await controller.queryDanmaku(0);

        // Complete the stale request now.
        staleGate.complete();
        await staleFuture;

        // Stale response must neither pollute dmState nor overwrite cid=200 data.
        expect(player.dmState, isEmpty);
        expect(
          controller.getCurrentDanmaku(1000)?.single.content,
          'fresh-cid-200',
        );
      },
    );

    test('_gen guard ignores in-flight response arriving after dispose()', () async {
      final gate = Completer<void>();
      adapter.handler = (cid, oneBasedSeg) async {
        await gate.future;
        return _grpcSuccess(
          DmSegMobileReply(
            state: 1,
            elems: <DanmakuElem>[
              _elem(id: 1, progressMs: 1000, content: 'late'),
            ],
          ),
        );
      };

      final player = _FakePlPlayerController();
      final controller = PlDanmakuController(400, player, false);

      final inFlight = controller.queryDanmaku(0);
      controller.dispose();
      gate.complete();
      await inFlight;

      expect(player.dmState, isEmpty);
      // Calling queryDanmaku after dispose is a safe no-op.
      await controller.queryDanmaku(1);
      expect(adapter.requests, <(int, int)>[(400, 1)]);
    });

    test('merges duplicate danmaku content and applies RuleFilter', () async {
      adapter.handler = (cid, oneBasedSeg) => Future<ResponseBody>.value(
        _grpcSuccess(
          DmSegMobileReply(
            elems: <DanmakuElem>[
              _elem(id: 1, progressMs: 1000, content: '233'),
              _elem(id: 2, progressMs: 1050, content: '233'),
              _elem(id: 3, progressMs: 1000, content: 'this is blocked'),
              _elem(id: 4, progressMs: 1000, content: 'ok', midHash: 'bad_hash'),
            ],
          ),
        ),
      );

      final player = _FakePlPlayerController(
        mergeDanmaku: true,
        filters: RuleFilter(
          <String>['blocked'],
          <RegExp>[],
          <String>{'bad_hash'},
        ),
      );
      final controller = PlDanmakuController(500, player, false);
      addTearDown(controller.dispose);

      await controller.queryDanmaku(0);

      // Bucket for progress 1000..1099 is 1000 ~/ 100 == 10.
      final bucket = controller.getCurrentDanmaku(1000);
      expect(bucket, hasLength(1));
      expect(bucket!.single.content, '233');
      expect(bucket.single.count, 2);
    });

    test('loads offline danmaku file in file-source mode', () async {
      final dmDir = await Directory.systemTemp.createTemp('piliplus-dm-file-');
      addTearDown(() async {
        if (dmDir.existsSync()) {
          await dmDir.delete(recursive: true);
        }
      });

      final reply = DmSegMobileReply(
        elems: <DanmakuElem>[
          _elem(id: 9, progressMs: 3500, content: 'offline-dm'),
        ],
      );
      File(
        path.join(dmDir.path, PathUtils.danmakuName),
      ).writeAsBytesSync(reply.writeToBuffer());

      final player = _FakePlPlayerController(
        dataSource: _FakeFileSource(dmDir.path),
      );
      final controller = PlDanmakuController(600, player, true);
      addTearDown(controller.dispose);

      controller.initFileDmIfNeeded();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(adapter.requests, isEmpty);
      expect(controller.getCurrentDanmaku(3500)?.single.content, 'offline-dm');
    });
  });
}
