import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/pages/danmaku/controller.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/danmaku/view.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:dio/dio.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _FakePlPlayerController implements PlPlayerController {
  _FakePlPlayerController({
    this.playbackSpeed = 1.0,
  }) : enableShowDanmaku = true.obs,
       filters = RuleFilter.empty(),
       dataSource = NetworkSource(
         videoSource: 'https://example.com/v.m4s',
         audioSource: null,
       );

  final List<ValueChanged<Duration>> _positionListeners =
      <ValueChanged<Duration>>[];
  final List<ValueChanged<PlayerStatus>> _statusListeners =
      <ValueChanged<PlayerStatus>>[];

  @override
  bool get mergeDanmaku => false;

  @override
  double playbackSpeed;

  @override
  int positionInMilliseconds = 0;

  @override
  bool showDanmaku = true;

  @override
  bool get showVipDanmaku => false;

  @override
  PlayerStatus playerStatus = PlayerStatus.playing;

  @override
  final RxBool enableShowDanmaku;

  @override
  DanmakuController<DanmakuExtra>? danmakuController;

  @override
  RuleFilter filters;

  @override
  Set<int> dmState = <int>{};

  @override
  String get midHash => '';

  @override
  DataSource dataSource;

  @override
  void addPositionListener(ValueChanged<Duration> listener) {
    _positionListeners.add(listener);
  }

  @override
  void removePositionListener(ValueChanged<Duration> listener) {
    _positionListeners.remove(listener);
  }

  @override
  void addStatusLister(ValueChanged<PlayerStatus> listener) {
    _statusListeners.add(listener);
  }

  @override
  void removeStatusLister(ValueChanged<PlayerStatus> listener) {
    _statusListeners.remove(listener);
  }

  void emitPosition(Duration position) {
    positionInMilliseconds = position.inMilliseconds;
    for (final listener in List<ValueChanged<Duration>>.of(
      _positionListeners,
    )) {
      listener(position);
    }
  }

  void emitStatus(PlayerStatus status) {
    playerStatus = status;
    for (final listener in List<ValueChanged<PlayerStatus>>.of(
      _statusListeners,
    )) {
      listener(status);
    }
  }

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

DanmakuElem _elem({
  required int id,
  required int progressMs,
  required String content,
  int mode = 1,
  int weight = 5,
}) {
  return DanmakuElem(
    id: Int64(id),
    progress: progressMs,
    content: content,
    mode: mode,
    weight: weight,
    color: 0xFFFFFF,
    fontsize: 25,
    midHash: 'user1',
  );
}

/// Builds one danmaku per 100ms bucket from 0ms through [maxMs] inclusive.
List<DanmakuElem> _buildEvery100msBuckets(int maxMs) {
  final elems = <DanmakuElem>[];
  var id = 1;
  for (var bucketMs = 0; bucketMs <= maxMs; bucketMs += 100) {
    // Offset +25ms inside the bucket to verify truncation to 100ms buckets.
    elems.add(
      _elem(
        id: id++,
        progressMs: bucketMs + 25,
        content: 'dm-$bucketMs',
      ),
    );
  }
  return elems;
}

List<String> _renderedTexts(DanmakuController<DanmakuExtra> controller) {
  return <String>[
    for (final track in controller.scrollDanmaku)
      for (final item in track) item.content.text,
  ];
}

Future<void> _mountDanmaku(
  WidgetTester tester, {
  required int cid,
  required _FakePlPlayerController player,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 600,
          child: PlDanmaku(
            cid: cid,
            playerController: player,
            isFullScreen: true,
            isFileSource: false,
          ),
        ),
      ),
    ),
  );
  // Advance FakeAsync so Dio's Stream.fromIterable / ResponseBody.fromBytes
  // zero-duration timers complete and populate segment 0 in PlDanmakuController.
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _ScriptedGrpcAdapter adapter;
  late bool origMassiveMode;
  late int origWeight;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-dm-drain-test-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    await GStorage.setting.put(SettingBoxKey.retryCount, 0);

    Request();
    adapter = _ScriptedGrpcAdapter();
    Request.dio.interceptors.clear();
    Request.dio.httpClientAdapter = adapter;

    origMassiveMode = DanmakuOptions.danmakuMassiveMode;
    origWeight = DanmakuOptions.danmakuWeight;
    // Ensure DanmakuScreen never drops emitted items due to track collision.
    DanmakuOptions.danmakuMassiveMode = true;
    DanmakuOptions.danmakuWeight = 0;
  });

  setUp(() {
    adapter.requests.clear();
    adapter.handler = null;
  });

  tearDownAll(() async {
    DanmakuOptions.danmakuMassiveMode = origMassiveMode;
    DanmakuOptions.danmakuWeight = origWeight;
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('PlDanmaku 250ms-tick to 100ms multi-bucket drain', () {
    testWidgets(
      '1x speed: 250ms ticks (0 -> 250 -> 500 -> 750 -> 1000ms) emit every 100ms bucket without drops',
      (tester) async {
        adapter.handler = (cid, seg) async =>
            _grpcSuccess(DmSegMobileReply(elems: _buildEvery100msBuckets(1200)));

        final player = _FakePlPlayerController(playbackSpeed: 1.0);
        await _mountDanmaku(tester, cid: 1001, player: player);

        final dm = player.danmakuController!;
        final emitted = <String>[];

        for (final ms in const <int>[0, 250, 500, 750, 1000]) {
          dm.clear();
          player.emitPosition(Duration(milliseconds: ms));
          emitted.addAll(_renderedTexts(dm));
        }

        final expected = <String>[
          for (var b = 0; b <= 1000; b += 100) 'dm-$b',
        ];
        expect(emitted, unorderedEquals(expected));
        expect(emitted.length, 11);

        // Duplicate ticks inside the same 100ms bucket must not re-emit.
        dm.clear();
        player
          ..emitPosition(const Duration(milliseconds: 1040))
          ..emitPosition(const Duration(milliseconds: 1099));
        expect(_renderedTexts(dm), isEmpty);

        // Stop DanmakuScreen ticker cleanly before widget teardown.
        player.emitStatus(PlayerStatus.paused);
      },
    );

    testWidgets(
      '2x speed: 500ms media steps emit every 100ms bucket from 0ms to 2000ms',
      (tester) async {
        adapter.handler = (cid, seg) async =>
            _grpcSuccess(DmSegMobileReply(elems: _buildEvery100msBuckets(2000)));

        final player = _FakePlPlayerController(playbackSpeed: 2.0);
        await _mountDanmaku(tester, cid: 1002, player: player);

        final dm = player.danmakuController!;
        final emitted = <String>[];

        for (final ms in const <int>[0, 500, 1000, 1500, 2000]) {
          dm.clear();
          player.emitPosition(Duration(milliseconds: ms));
          emitted.addAll(_renderedTexts(dm));
        }

        final expected = <String>[
          for (var b = 0; b <= 2000; b += 100) 'dm-$b',
        ];
        expect(emitted, unorderedEquals(expected));
        expect(emitted.length, 21);

        player.emitStatus(PlayerStatus.paused);
      },
    );

    testWidgets(
      '3x speed: 750ms media steps emit every 100ms bucket from 0ms to 3000ms',
      (tester) async {
        adapter.handler = (cid, seg) async =>
            _grpcSuccess(DmSegMobileReply(elems: _buildEvery100msBuckets(3000)));

        final player = _FakePlPlayerController(playbackSpeed: 3.0);
        await _mountDanmaku(tester, cid: 1003, player: player);

        final dm = player.danmakuController!;
        final emitted = <String>[];

        for (final ms in const <int>[0, 750, 1500, 2250, 3000]) {
          dm.clear();
          player.emitPosition(Duration(milliseconds: ms));
          emitted.addAll(_renderedTexts(dm));
        }

        final expected = <String>[
          for (var b = 0; b <= 3000; b += 100) 'dm-$b',
        ];
        expect(emitted, unorderedEquals(expected));
        expect(emitted.length, 31);

        player.emitStatus(PlayerStatus.paused);
      },
    );

    testWidgets(
      'backward seek resets latestAddedPosition and emits only the target bucket before resuming drain',
      (tester) async {
        adapter.handler = (cid, seg) async =>
            _grpcSuccess(DmSegMobileReply(elems: _buildEvery100msBuckets(1500)));

        final player = _FakePlPlayerController();
        await _mountDanmaku(tester, cid: 1004, player: player);

        final dm = player.danmakuController!;
        player
          ..emitPosition(Duration.zero)
          ..emitPosition(const Duration(milliseconds: 500))
          ..emitPosition(const Duration(milliseconds: 1000));

        // Seek backward from 1000ms -> 350ms (bucket 300).
        dm.clear();
        player.emitPosition(const Duration(milliseconds: 350));
        expect(_renderedTexts(dm), <String>['dm-300']);

        // Next forward tick drains 400, 500, 600 normally.
        dm.clear();
        player.emitPosition(const Duration(milliseconds: 620));
        expect(
          _renderedTexts(dm),
          unorderedEquals(<String>['dm-400', 'dm-500', 'dm-600']),
        );

        player.emitStatus(PlayerStatus.paused);
      },
    );

    testWidgets(
      'forward jump >1000ms resets instead of flooding intermediate buckets, while ==1000ms drains all',
      (tester) async {
        adapter.handler = (cid, seg) async =>
            _grpcSuccess(DmSegMobileReply(elems: _buildEvery100msBuckets(4000)));

        final player = _FakePlPlayerController();
        await _mountDanmaku(tester, cid: 1005, player: player);

        final dm = player.danmakuController!;
        player.emitPosition(const Duration(milliseconds: 500));

        // Exact 1000ms delta (500 -> 1500): should drain 600..1500 (10 buckets).
        dm.clear();
        player.emitPosition(const Duration(milliseconds: 1500));
        expect(
          _renderedTexts(dm),
          unorderedEquals(<String>[
            for (var b = 600; b <= 1500; b += 100) 'dm-$b',
          ]),
        );

        // >1000ms jump (1500 -> 3200, delta = 1700): emits ONLY bucket 3200.
        dm.clear();
        player.emitPosition(const Duration(milliseconds: 3200));
        expect(_renderedTexts(dm), <String>['dm-3200']);

        // Subsequent normal tick (3200 -> 3450) drains 3300 and 3400.
        dm.clear();
        player.emitPosition(const Duration(milliseconds: 3450));
        expect(
          _renderedTexts(dm),
          unorderedEquals(<String>['dm-3300', 'dm-3400']),
        );

        player.emitStatus(PlayerStatus.paused);
      },
    );
  });

  group('PlDanmakuController _lastTouchedSegment optimization & cache eviction', () {
    test(
      'repeated same-segment lookups preserve MRU order and evict oldest untouched segment',
      () async {
        adapter.handler = (cid, oneBasedSeg) async {
          final seg = oneBasedSeg - 1;
          final base = seg * DmUtils.segLength;
          return _grpcSuccess(
            DmSegMobileReply(
              elems: <DanmakuElem>[
                _elem(id: seg * 10 + 1, progressMs: base + 100, content: 's$seg-100'),
                _elem(id: seg * 10 + 2, progressMs: base + 200, content: 's$seg-200'),
                _elem(id: seg * 10 + 3, progressMs: base + 300, content: 's$seg-300'),
              ],
            ),
          );
        };

        final controller = PlDanmakuController(
          2001,
          _FakePlPlayerController(),
          false,
        );
        addTearDown(controller.dispose);

        // Fill all 4 LRU slots: segments 0, 1, 2, 3.
        for (var seg = 0; seg < 4; seg++) {
          await controller.queryDanmaku(seg);
        }
        expect(adapter.requests, hasLength(4));

        // First lookup in segment 0 promotes segment 0 to MRU and sets
        // _lastTouchedSegment = 0; repeated lookups hit the fast path.
        expect(controller.getCurrentDanmaku(100)?.single.content, 's0-100');
        expect(controller.getCurrentDanmaku(200)?.single.content, 's0-200');
        expect(controller.getCurrentDanmaku(300)?.single.content, 's0-300');
        expect(adapter.requests, hasLength(4));

        // Loading segment 4 must evict segment 1 (LRU), keeping 0, 2, 3, 4.
        await controller.queryDanmaku(4);
        expect(adapter.requests, hasLength(5));
        expect(controller.getCurrentDanmaku(100)?.single.content, 's0-100');
        expect(
          controller.getCurrentDanmaku(2 * DmUtils.segLength + 100)?.single.content,
          's2-100',
        );
        expect(
          controller.getCurrentDanmaku(3 * DmUtils.segLength + 100)?.single.content,
          's3-100',
        );
        expect(
          controller.getCurrentDanmaku(4 * DmUtils.segLength + 100)?.single.content,
          's4-100',
        );
        expect(adapter.requests, hasLength(5));

        // Loading segments 5, 6, 7 pushes segment 0 out of the 4-segment cache.
        await controller.queryDanmaku(5);
        await controller.queryDanmaku(6);
        await controller.queryDanmaku(7);
        expect(adapter.requests, hasLength(8));

        // Segment 0 is now evicted; lookup returns null and triggers refetch.
        final refetchDone = Completer<void>();
        final prev = adapter.handler!;
        adapter.handler = (cid, oneBasedSeg) async {
          final res = await prev(cid, oneBasedSeg);
          if (oneBasedSeg == 1 && !refetchDone.isCompleted) {
            refetchDone.complete();
          }
          return res;
        };

        expect(controller.getCurrentDanmaku(100), isNull);
        await refetchDone.future;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(controller.getCurrentDanmaku(100)?.single.content, 's0-100');

        // reset() clears cache and resets _lastTouchedSegment for the new cid.
        controller.reset(2002);
        await controller.queryDanmaku(0);
        expect(adapter.requests.last, (2002, 1));
        expect(controller.getCurrentDanmaku(200)?.single.content, 's0-200');
      },
    );
  });
}
