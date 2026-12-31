import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/http/pgc.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';
import 'package:PiliPlus/models_new/space/space/tab2.dart';
import 'package:PiliPlus/pages/danmaku_block/controller.dart';
import 'package:PiliPlus/pages/member/controller.dart';
import 'package:PiliPlus/pages/member_contribute/controller.dart';
import 'package:PiliPlus/services/audio_session.dart';
import 'package:PiliPlus/services/shutdown_timer_service.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _CaptureHttpClientAdapter implements HttpClientAdapter {
  _CaptureHttpClientAdapter(this._handler);

  Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<RequestOptions> captured = <RequestOptions>[];

  set handler(Future<ResponseBody> Function(RequestOptions options) next) {
    _handler = next;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    captured.add(options);
    return _handler(options);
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

class _ShutdownProbeWidget extends StatefulWidget {
  const _ShutdownProbeWidget({super.key});

  @override
  State<_ShutdownProbeWidget> createState() => _ShutdownProbeState();
}

class _ShutdownProbeState extends State<_ShutdownProbeWidget>
    with ShutdownMixin {
  @override
  Widget build(BuildContext context) {
    return Obx(() => Text(countdownText.value ?? 'empty'));
  }
}

class _StubMemberController extends MemberController {
  _StubMemberController({
    required super.mid,
    List<SpaceTab2>? initialTab2,
    bool? initialHasSeasonOrSeries,
  }) {
    tab2 = initialTab2;
    hasSeasonOrSeries = initialHasSeasonOrSeries;
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    // Skip real network queryData() in unit tests while honoring onInit super.
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late HttpClientAdapter originalAdapter;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-p-services-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'wave-p-test-buvid',
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
    });
    Request();
    originalAdapter = Request.dio.httpClientAdapter;
  });

  tearDownAll(() async {
    Request.dio.httpClientAdapter = originalAdapter;
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  tearDown(() {
    shutdownTimerService.reset();
    Request.dio.httpClientAdapter = originalAdapter;
    Get.reset();
  });

  group('ShutdownMixin & ShutdownTimerService', () {
    testWidgets(
      'ShutdownMixin starts with null countdownText and disposes cleanly without closing Rx before child Obx',
      (tester) async {
        shutdownTimerService.reset();
        final probeKey = GlobalKey<_ShutdownProbeState>();

        await tester.pumpWidget(
          MaterialApp(home: _ShutdownProbeWidget(key: probeKey)),
        );

        final state = probeKey.currentState!;
        expect(state.countdownText.value, isNull);
        expect(state.countdownText.subject.isClosed, isFalse);
        expect(find.text('empty'), findsOneWidget);

        // Unmount widget to trigger ShutdownMixin.dispose() without crashing child Obx.
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pump();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ShutdownPanel mounts with null countdown and disposes cleanly',
      (tester) async {
        shutdownTimerService.reset();
        String? capturedText = 'sentinel';

        await tester.pumpWidget(
          MaterialApp(
            home: ShutdownPanel(
              buildCountdownText: (text) {
                capturedText = text;
                return Text(text ?? 'idle');
              },
              builder: (context, countdown, onCountdown, setState) {
                return Center(child: countdown);
              },
            ),
          ),
        );

        expect(capturedText, isNull);
        expect(find.text('idle'), findsOneWidget);

        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pump();
      },
    );

    test('ShutdownTimerService.reset clears timer and waiting flags safely', () {
      shutdownTimerService.reset();
      expect(shutdownTimerService.isActive, isFalse);
      expect(shutdownTimerService.deadline, isNull);
      expect(shutdownTimerService.isWaiting, isFalse);
    });
  });

  group('AudioSessionHandler lifecycle & dispose idempotency', () {
    test(
      'dispose() is safe before initialization finishes and idempotent across repeated calls',
      () async {
        final handler = AudioSessionHandler();

        // Immediate dispose while initSession() may still be pending.
        await expectLater(handler.dispose(), completes);
        await expectLater(handler.dispose(), completes);

        // Allow initSession() microtasks to settle, then dispose repeatedly.
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await expectLater(handler.dispose(), completes);
        await expectLater(handler.dispose(), completes);
      },
    );

    test(
      'initSession, setActive, and repeated dispose() complete cleanly without throwing',
      () async {
        final handler = AudioSessionHandler();

        await expectLater(handler.initSession(), completes);
        await expectLater(handler.setActive(true), completion(isA<bool>()));
        await expectLater(handler.setActive(false), completion(isA<bool>()));

        // Re-initializing cancels prior subscriptions cleanly; repeated dispose
        // calls remain safe no-ops.
        await expectLater(handler.initSession(), completes);
        await expectLater(handler.dispose(), completes);
        await expectLater(handler.dispose(), completes);
      },
    );
  });

  group('Wave P crash guards & controller invariants', () {
    test(
      'MemberContributeCtr clamps out-of-range initialIndex without throwing',
      () {
        const tag = 'member_clamp_test';
        final stubMember = _StubMemberController(
          mid: 1001,
          initialHasSeasonOrSeries: false,
          initialTab2: const <SpaceTab2>[
            SpaceTab2(
              param: 'contribute',
              title: '投稿',
              items: <SpaceTab2Item>[
                SpaceTab2Item(param: 'video', title: '视频'),
                SpaceTab2Item(param: 'article', title: '专栏'),
              ],
            ),
          ],
        );
        Get.put<MemberController>(stubMember, tag: tag);

        final highIdxCtr = Get.put(
          MemberContributeCtr(heroTag: tag, initialIndex: 99),
          tag: 'high',
        );
        expect(highIdxCtr.tabController, isNotNull);
        expect(highIdxCtr.tabController!.length, 2);
        expect(highIdxCtr.tabController!.index, 1);

        final negIdxCtr = Get.put(
          MemberContributeCtr(heroTag: tag, initialIndex: -5),
          tag: 'neg',
        );
        expect(negIdxCtr.tabController, isNotNull);
        expect(negIdxCtr.tabController!.index, 0);

        Get
          ..delete<MemberContributeCtr>(tag: 'high')
          ..delete<MemberContributeCtr>(tag: 'neg');
      },
    );

    test(
      'MemberContributeCtr copies contribute.items without mutating source or duplicating ugcSeason',
      () {
        const tag = 'member_no_dup_test';
        final sourceItems = <SpaceTab2Item>[
          const SpaceTab2Item(param: 'video', title: '视频'),
          const SpaceTab2Item(param: 'opus', title: '图文'),
        ];
        final stubMember = _StubMemberController(
          mid: 1002,
          initialHasSeasonOrSeries: true,
          initialTab2: <SpaceTab2>[
            SpaceTab2(param: 'contribute', title: '投稿', items: sourceItems),
          ],
        );
        Get.put<MemberController>(stubMember, tag: tag);

        final ctr1 = Get.put(
          MemberContributeCtr(heroTag: tag, initialIndex: 0),
          tag: 'first',
        );
        expect(ctr1.items, hasLength(3));
        expect(ctr1.items!.last.param, 'ugcSeason');
        // Source list on MemberController must remain unmutated.
        expect(sourceItems, hasLength(2));

        Get.delete<MemberContributeCtr>(tag: 'first');

        // Re-initializing produces exactly one ugcSeason tab, never duplicates.
        final ctr2 = Get.put(
          MemberContributeCtr(heroTag: tag, initialIndex: 2),
          tag: 'second',
        );
        expect(
          ctr2.items!.where((e) => e.param == 'ugcSeason'),
          hasLength(1),
        );
        expect(ctr2.tabController!.length, 3);
        expect(ctr2.tabController!.index, 2);

        // Even if source already has ugcSeason, it must not be duplicated.
        sourceItems.add(const SpaceTab2Item(param: 'ugcSeason', title: '合集'));
        final ctr3 = Get.put(
          MemberContributeCtr(heroTag: tag, initialIndex: 0),
          tag: 'third',
        );
        expect(
          ctr3.items!.where((e) => e.param == 'ugcSeason'),
          hasLength(1),
        );
        expect(ctr3.items, hasLength(3));
      },
    );

    test(
      'MemberContributeCtr skips TabController when contribute has <= 1 item',
      () {
        const tag = 'member_single_item';
        final stubMember = _StubMemberController(
          mid: 1003,
          initialHasSeasonOrSeries: true,
          initialTab2: const <SpaceTab2>[
            SpaceTab2(
              param: 'contribute',
              title: '投稿',
              items: <SpaceTab2Item>[
                SpaceTab2Item(param: 'video', title: '视频'),
              ],
            ),
          ],
        );
        Get.put<MemberController>(stubMember, tag: tag);

        final ctr = Get.put(
          MemberContributeCtr(heroTag: tag, initialIndex: 0),
          tag: tag,
        );
        expect(ctr.items, hasLength(1));
        expect(ctr.tabs, isNull);
        expect(ctr.tabController, isNull);
      },
    );

    testWidgets(
      'DanmakuBlockController guards against late responses after close and deletes by id safely',
      (tester) async {
        final originalTransformer = Request.dio.transformer;
        Request.dio.transformer = SyncTransformer();
        addTearDown(() => Request.dio.transformer = originalTransformer);

        await tester.pumpWidget(
          MaterialApp(
            builder: FlutterSmartDialog.init(),
            home: const SizedBox.shrink(),
          ),
        );

        final initCompleter = Completer<ResponseBody>();
        final adapter = _CaptureHttpClientAdapter((options) {
          if (options.path == Api.danmakuFilter) {
            return initCompleter.future;
          }
          return Future<ResponseBody>.value(
            _jsonResponse(const <String, dynamic>{'code': 0, 'data': null}),
          );
        });
        Request.dio.httpClientAdapter = adapter;

        // 1) Closing while queryDanmakuFilter() is in flight must not mutate rules.
        final closedCtr = Get.put(DanmakuBlockController(), tag: 'closed');
        await tester.pump();
        Get.delete<DanmakuBlockController>(tag: 'closed');
        expect(closedCtr.isClosed, isTrue);

        initCompleter.complete(
          _jsonResponse(const <String, dynamic>{
            'code': 0,
            'data': <String, dynamic>{
              'rule': <Map<String, dynamic>>[
                <String, dynamic>{'id': 1, 'type': 0, 'filter': 'spam'},
              ],
            },
          }),
        );
        await tester.pump();
        await tester.pump();

        expect(closedCtr.rules[0], isEmpty);
        expect(closedCtr.rules[1], isEmpty);
        expect(closedCtr.rules[2], isEmpty);

        // 2) danmakuFilterDel deletes by id (not stale/out-of-bounds itemIndex).
        adapter.handler = (options) async {
          if (options.path == Api.danmakuFilter) {
            return _jsonResponse(const <String, dynamic>{
              'code': 0,
              'data': <String, dynamic>{
                'rule': <Map<String, dynamic>>[
                  <String, dynamic>{'id': 10, 'type': 0, 'filter': 'a'},
                  <String, dynamic>{'id': 20, 'type': 0, 'filter': 'b'},
                  <String, dynamic>{'id': 30, 'type': 0, 'filter': 'c'},
                ],
                'toast': '',
              },
            });
          }
          return _jsonResponse(const <String, dynamic>{'code': 0, 'data': null});
        };

        final activeCtr = Get.put(DanmakuBlockController(), tag: 'active');
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          adapter.captured.map((e) => e.path),
          contains(Api.danmakuFilter),
        );
        expect(activeCtr.rules[0].map((e) => e.id).toList(), <int>[10, 20, 30]);

        // Pass stale out-of-bounds itemIndex (99) — removeWhere((e) => e.id == id)
        // must remove id=20 cleanly without RangeError.
        final delFuture = activeCtr.danmakuFilterDel(0, 99, 20);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
        await delFuture;
        expect(activeCtr.rules[0].map((e) => e.id).toList(), <int>[10, 30]);

        // 3) Closing while danmakuFilterAdd is in flight must not append to rules.
        final addCompleter = Completer<ResponseBody>();
        adapter.handler = (options) => addCompleter.future;

        final addFuture = activeCtr.danmakuFilterAdd(filter: 'late', type: 0);
        await tester.pump(const Duration(milliseconds: 50));
        Get.delete<DanmakuBlockController>(tag: 'active');
        expect(activeCtr.isClosed, isTrue);

        addCompleter.complete(
          _jsonResponse(const <String, dynamic>{
            'code': 0,
            'data': <String, dynamic>{'id': 40, 'type': 0, 'filter': 'late'},
          }),
        );
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
        await addFuture;
        expect(activeCtr.rules[0].map((e) => e.id).toList(), <int>[10, 30]);

        unawaited(SmartDialog.dismiss<void>(status: SmartStatus.allToast));
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(seconds: 1));
      },
    );

    test(
      'DanmakuBlockDataModel partitions rule types and normalizes empty toast',
      () {
        final model = DanmakuBlockDataModel.fromJson(const <String, dynamic>{
          'rule': <Map<String, dynamic>>[
            <String, dynamic>{'id': 1, 'type': 0, 'filter': 'kw'},
            <String, dynamic>{'id': 2, 'type': 1, 'filter': 're.*'},
            <String, dynamic>{'id': 3, 'type': 2, 'filter': 'deadbeef'},
          ],
          'toast': '',
          'valid': 1,
          'ver': 2,
        });
        expect(model.rule.single.id, 1);
        expect(model.rule1.single.id, 2);
        expect(model.rule2.single.id, 3);
        expect(model.toast, isNull);
      },
    );

    test(
      'PiliScheme.routePushFromUrl safely rejects malformed URIs and overflowing numeric IDs',
      () async {
        const edgeInputs = <String>[
          '',
          'http://[::1:bad',
          'bilibili://video/not_a_number',
          'bilibili://video/99999999999999999999999999999',
          'bilibili://space/abc',
          'bilibili://comment/detail/1/not_a_number/2',
          'https://live.bilibili.com/invalid_room',
        ];
        for (final raw in edgeInputs) {
          final ok = await PiliScheme.routePushFromUrl(raw, selfHandle: true);
          expect(ok, isFalse, reason: 'Expected false for malformed "$raw"');
        }
      },
    );
  });

  group('Wave P4 silent HTTP endpoints send extra["silent"] == true', () {
    late _CaptureHttpClientAdapter adapter;

    setUp(() {
      adapter = _CaptureHttpClientAdapter((options) async {
        return _jsonResponse(const <String, dynamic>{'code': 0, 'data': null});
      });
      Request.dio.httpClientAdapter = adapter;
    });

    test('PgcHttp.pgcTimeline sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'result': <Object?>[],
      });

      final res = await PgcHttp.pgcTimeline(before: 6, after: 6);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.pgcTimeline);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('FavHttp.favPgc sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'list': <Object?>[], 'total': 0},
      });

      final res = await FavHttp.favPgc(type: 1, pn: 1, mid: 12345);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.favPgc);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('MsgHttp.imUserInfos sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <Object?>[],
      });

      final res = await MsgHttp.imUserInfos(uids: '100,200');
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.imUserInfos);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('MsgHttp.getSessionSs sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{},
      });

      final res = await MsgHttp.getSessionSs(talkerUid: 100);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.getSessionSs);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('MsgHttp.getMsgDnd sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'uid_settings': <Object?>[]},
      });

      final res = await MsgHttp.getMsgDnd(uidsStr: '100,200');
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.getMsgDnd);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('ReplyHttp.getEmoteList sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'packages': <Object?>[]},
      });

      final res = await ReplyHttp.getEmoteList(business: 'reply');
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.myEmote);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });

    test('SearchHttp.searchTrending sends extra["silent"] == true', () async {
      adapter.handler = (_) async => _jsonResponse(const <String, dynamic>{
        'code': 0,
        'data': <String, dynamic>{'list': <Object?>[]},
      });

      final res = await SearchHttp.searchTrending(limit: 10);
      expect(res, isA<Success<dynamic>>());
      expect(adapter.captured, hasLength(1));
      expect(adapter.captured.single.path, Api.searchTrending);
      expect(adapter.captured.single.extra['silent'], isTrue);
    });
  });
}
