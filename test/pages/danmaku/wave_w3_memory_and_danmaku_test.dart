import 'dart:io';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/pages/danmaku/controller.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/danmaku/view.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/json_file_handler.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
// Directly import the HarmonyOS plugin implementation under ohos_plugins/ so
// both root `flutter analyze` and `.ohos_ephemeral` `flutter test` target the
// OHOS implementation rather than upstream pub-cache packages.
// ignore: avoid_relative_lib_imports, always_use_package_imports
import '../../../ohos_plugins/media_kit/lib/src/player/ohos_player_channel.dart';

class _FakePlPlayerController implements PlPlayerController {
  _FakePlPlayerController({
    this.mergeDanmaku = false,
    this.midHash = '',
    RuleFilter? filters,
  }) : enableShowDanmaku = true.obs,
       filters = filters ?? RuleFilter.empty(),
       dataSource = NetworkSource(
         videoSource: 'https://example.com/v.m4s',
         audioSource: null,
       );

  final List<ValueChanged<Duration>> _positionListeners =
      <ValueChanged<Duration>>[];
  final List<ValueChanged<PlayerStatus>> _statusListeners =
      <ValueChanged<PlayerStatus>>[];

  @override
  final bool mergeDanmaku;

  @override
  double playbackSpeed = 1.0;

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
  final String midHash;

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
  String midHash = 'other_user',
}) {
  return DanmakuElem(
    id: Int64(id),
    progress: progressMs,
    content: content,
    mode: mode,
    weight: weight,
    color: 0xFFFFFF,
    fontsize: 25,
    midHash: midHash,
  );
}

List<DanmakuItem<DanmakuExtra>> _allScrollItems(
  DanmakuController<DanmakuExtra> controller,
) {
  return <DanmakuItem<DanmakuExtra>>[
    for (final track in controller.scrollDanmaku) ...track,
  ];
}

List<DanmakuItem<DanmakuExtra>> _allStaticItems(
  DanmakuController<DanmakuExtra> controller,
) {
  return <DanmakuItem<DanmakuExtra>>[
    for (final item in controller.staticDanmaku) ?item,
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
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _ScriptedGrpcAdapter adapter;
  late bool origMassiveMode;
  late int origWeight;
  late Set<int> origBlockTypes;
  late Account origMainAccount;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-w3-dm-test-');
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
    origBlockTypes = Set<int>.of(DanmakuOptions.blockTypes);
    origMainAccount = Accounts.accountMode[AccountType.main.index];

    DanmakuOptions.danmakuMassiveMode = true;
    DanmakuOptions.danmakuWeight = 0;
  });

  setUp(() {
    adapter.requests.clear();
    adapter.handler = null;
    DanmakuOptions.blockTypes
      ..clear()
      ..addAll(origBlockTypes);
    DanmakuOptions.danmakuMassiveMode = true;
    DanmakuOptions.danmakuWeight = 0;
    Accounts.accountMode[AccountType.main.index] = origMainAccount;
  });

  tearDownAll(() async {
    DanmakuOptions.danmakuMassiveMode = origMassiveMode;
    DanmakuOptions.danmakuWeight = origWeight;
    DanmakuOptions.blockTypes
      ..clear()
      ..addAll(origBlockTypes);
    Accounts.accountMode[AccountType.main.index] = origMainAccount;
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('JsonFileHandler.lazy', () {
    const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

    test(
      'constructs synchronously without invoking path_provider or touching filesystem',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final pathProviderCalls = <String>[];
        messenger.setMockMethodCallHandler(pathProviderChannel, (call) {
          pathProviderCalls.add(call.method);
          return Future<Object?>.error(
            PlatformException(
              code: 'TEST_UNEXPECTED_FS_ACCESS',
              message: 'path_provider must not be invoked during lazy init',
            ),
          );
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(pathProviderChannel, null),
        );

        final lazy = JsonFileHandler.lazy(
          enableDeviceParameters: false,
          enableApplicationParameters: false,
          printLogs: true,
        );
        expect(lazy, isA<JsonFileHandler>());
        expect(lazy.enableDeviceParameters, isFalse);
        expect(lazy.enableApplicationParameters, isFalse);
        expect(lazy.printLogs, isTrue);
        expect(pathProviderCalls, isEmpty);

        final initialized = await JsonFileHandler.init(
          enableStackTrace: false,
        );
        expect(initialized, isNotNull);
        expect(initialized!.enableStackTrace, isFalse);
        expect(pathProviderCalls, isEmpty);
      },
    );
  });

  group('OhosPlayerChannel.create', () {
    const playerChannel = MethodChannel('com.piliplus.harmony/player');

    test(
      'defaults diagnostics to false and parses native session handle',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final calls = <MethodCall>[];
        messenger.setMockMethodCallHandler(playerChannel, (call) async {
          calls.add(call);
          if (call.method == 'create') {
            return <String, Object?>{'sessionId': 42, 'textureId': 7};
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(playerChannel, null),
        );

        final handle = await OhosPlayerChannel.create();
        expect(handle, isNotNull);
        expect(handle!.sessionId, 42);
        expect(handle.textureId, 7);
        expect(calls, hasLength(1));
        expect(calls.single.method, 'create');
        expect(
          calls.single.arguments,
          equals(<String, Object?>{'diagnostics': false}),
        );

        final diagHandle = await OhosPlayerChannel.create(diagnostics: true);
        expect(diagHandle, isNotNull);
        expect(calls, hasLength(2));
        expect(
          calls.last.arguments,
          equals(<String, Object?>{'diagnostics': true}),
        );
      },
    );
  });

  group('PlDanmaku blockTypes pre-filter & per-tick burst cap', () {
    testWidgets(
      'blocked scroll & malformed JSON special danmaku are skipped before addDanmaku and do not burn tick budget',
      (tester) async {
        DanmakuOptions.blockTypes
          ..clear()
          ..addAll(const <int>[2, 7]);

        final elems = <DanmakuElem>[
          // 30 blocked scroll danmaku + 30 malformed JSON mode-7 special danmaku
          // exceed _maxAttemptedPerTick (48); if they were not pre-filtered
          // before attemptedInTick++ and jsonDecode, they would throw or starve
          // the unblocked top/bottom danmaku queued after them.
          for (var i = 0; i < 30; i++)
            _elem(
              id: 100 + i,
              progressMs: 100,
              content: 'blocked-scroll-$i',
              mode: 1,
            ),
          for (var i = 0; i < 30; i++)
            _elem(
              id: 200 + i,
              progressMs: 100,
              content: '{malformed-special-json-$i',
              mode: 7,
            ),
          _elem(id: 301, progressMs: 100, content: 'allowed-top', mode: 5),
          _elem(id: 302, progressMs: 100, content: 'allowed-bottom', mode: 4),
        ];

        adapter.handler = (cid, seg) async =>
            _grpcSuccess(DmSegMobileReply(elems: elems));

        final player = _FakePlPlayerController();
        await _mountDanmaku(tester, cid: 3001, player: player);

        final dm = player.danmakuController!;
        dm.clear();
        player.emitPosition(const Duration(milliseconds: 100));

        expect(_allScrollItems(dm), isEmpty);
        expect(dm.specialDanmaku, isEmpty);
        final staticTexts = _allStaticItems(dm)
            .map((item) => item.content.text)
            .toList();
        expect(
          staticTexts,
          unorderedEquals(<String>['allowed-top', 'allowed-bottom']),
        );

        player.emitStatus(PlayerStatus.paused);
      },
    );

    testWidgets(
      'dense 60-danmaku single 250ms tick caps non-self admissions at 20 while always admitting isSelf',
      (tester) async {
        DanmakuOptions.blockTypes.clear();
        Accounts.accountMode[AccountType.main.index] = LoginAccount(
          cookieJar: DefaultCookieJar(),
          accessKey: '',
          refresh: '',
          buvid: 'test-buvid',
        );

        const selfHash = 'self_mid_hash';
        final elems = <DanmakuElem>[
          // 60 non-self danmaku distributed across buckets 100ms & 200ms
          // (drained together by the 0ms -> 250ms tick).
          for (var i = 0; i < 30; i++)
            _elem(
              id: 1000 + i,
              progressMs: 100,
              content: 'burst-a-$i',
            ),
          for (var i = 0; i < 30; i++)
            _elem(
              id: 2000 + i,
              progressMs: 200,
              content: 'burst-b-$i',
            ),
          // Self-sent danmaku placed AFTER all 60 burst items so addedInTick
          // has already hit 20; both must still be admitted.
          _elem(
            id: 9001,
            progressMs: 200,
            content: 'self-dm-1',
            midHash: selfHash,
          ),
          _elem(
            id: 9002,
            progressMs: 200,
            content: 'self-dm-2',
            midHash: selfHash,
          ),
          // Next tick bucket (400ms) verifies per-tick cap resets cleanly.
          _elem(
            id: 9500,
            progressMs: 400,
            content: 'next-tick-dm',
          ),
        ];

        adapter.handler = (cid, seg) async =>
            _grpcSuccess(DmSegMobileReply(elems: elems));

        final player = _FakePlPlayerController(midHash: selfHash);
        await _mountDanmaku(tester, cid: 3002, player: player);

        final dm = player.danmakuController!;
        dm.clear();
        player
          ..emitPosition(Duration.zero)
          ..emitPosition(const Duration(milliseconds: 250));

        final items = _allScrollItems(dm);
        final nonSelfItems = items.where((item) => !item.content.selfSend);
        final selfItems = items.where((item) => item.content.selfSend);

        expect(nonSelfItems.length, 20);
        expect(
          selfItems.map((item) => item.content.text),
          unorderedEquals(<String>['self-dm-1', 'self-dm-2']),
        );
        expect(items.length, 22);

        // Next 250ms tick starts with a fresh per-tick budget.
        dm.clear();
        player.emitPosition(const Duration(milliseconds: 500));
        expect(
          _allScrollItems(dm).map((item) => item.content.text),
          equals(<String>['next-tick-dm']),
        );

        player.emitStatus(PlayerStatus.paused);
      },
    );
  });

  group('PlDanmakuController handleDanmaku mergeDanmaku: false', () {
    test(
      'preserves every duplicate and distinct entry without merging while still applying RuleFilter',
      () async {
        final elems = <DanmakuElem>[
          _elem(id: 1, progressMs: 110, content: 'same-text'),
          _elem(id: 2, progressMs: 120, content: 'same-text'),
          _elem(id: 3, progressMs: 210, content: 'same-text'),
          _elem(id: 4, progressMs: 220, content: 'unique-text'),
          _elem(id: 5, progressMs: 230, content: 'blocked-word'),
        ];
        adapter.handler = (cid, seg) async =>
            _grpcSuccess(DmSegMobileReply(elems: elems));

        final player = _FakePlPlayerController(
          mergeDanmaku: false,
          filters: RuleFilter(<String>['blocked-word'], <RegExp>[], <String>{}),
        );
        final controller = PlDanmakuController(4001, player, false);
        addTearDown(controller.dispose);

        await controller.queryDanmaku(0);

        final bucket100 = controller.getCurrentDanmaku(100);
        final bucket200 = controller.getCurrentDanmaku(200);
        expect(bucket100, isNotNull);
        expect(bucket200, isNotNull);

        // All duplicate 'same-text' items are preserved unmerged (count untouched).
        expect(
          bucket100!.map((e) => (e.id.toInt(), e.content, e.count)),
          equals(<(int, String, int)>[
            (1, 'same-text', 0),
            (2, 'same-text', 0),
          ]),
        );
        expect(
          bucket200!.map((e) => (e.id.toInt(), e.content, e.count)),
          equals(<(int, String, int)>[
            (3, 'same-text', 0),
            (4, 'unique-text', 0),
          ]),
        );

        // Calling handleDanmaku with empty list is a safe no-op.
        controller.handleDanmaku(const <DanmakuElem>[]);
        expect(controller.getCurrentDanmaku(100), hasLength(2));
        expect(controller.getCurrentDanmaku(200), hasLength(2));
      },
    );
  });
}
