import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/section.dart';
import 'package:PiliPlus/pages/dynamics/widgets/vote.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/widgets/player_overlay_layout.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/bottom_control.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piliplus_share/video_box_constraints.dart';

class _VideoBoxConstraintHost extends SingleChildRenderObjectWidget {
  const _VideoBoxConstraintHost({
    required this.width,
    required this.height,
    required this.videoHeight,
    required this.minVideoHeight,
    required super.child,
  });

  final double width;
  final double height;
  final double videoHeight;
  final double minVideoHeight;

  @override
  _RenderVideoBoxConstraintHost createRenderObject(BuildContext context) {
    return _RenderVideoBoxConstraintHost(
      width: width,
      height: height,
      videoHeight: videoHeight,
      minVideoHeight: minVideoHeight,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVideoBoxConstraintHost renderObject,
  ) {
    renderObject
      ..targetWidth = width
      ..targetHeight = height
      ..videoHeight = videoHeight
      ..minVideoHeight = minVideoHeight;
  }
}

class _RenderVideoBoxConstraintHost extends RenderProxyBox {
  _RenderVideoBoxConstraintHost({
    required double width,
    required double height,
    required double videoHeight,
    required double minVideoHeight,
  }) : _targetWidth = width,
       _targetHeight = height,
       _targetVideoHeight = videoHeight,
       _targetMinVideoHeight = minVideoHeight;

  double _targetWidth;
  set targetWidth(double value) {
    if (_targetWidth == value) return;
    _targetWidth = value;
    markNeedsLayout();
  }

  double _targetHeight;
  set targetHeight(double value) {
    if (_targetHeight == value) return;
    _targetHeight = value;
    markNeedsLayout();
  }

  double _targetVideoHeight;
  set videoHeight(double value) {
    if (_targetVideoHeight == value) return;
    _targetVideoHeight = value;
    markNeedsLayout();
  }

  double _targetMinVideoHeight;
  set minVideoHeight(double value) {
    if (_targetMinVideoHeight == value) return;
    _targetMinVideoHeight = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final videoConstraints = VideoBoxConstraints.tight(
      Size(_targetWidth, _targetHeight),
      videoHeight: _targetVideoHeight,
      minVideoHeight: _targetMinVideoHeight,
    );
    child!.layout(videoConstraints, parentUsesSize: true);
    size = constraints.constrain(child!.size);
  }
}

class _FakePlPlayerController extends Fake implements PlPlayerController {
  @override
  bool get showSeekPreview => false;

  @override
  bool get isFileSource => false;

  @override
  int get progress => position.value;

  @override
  final RxInt position = 10.obs;

  @override
  final RxInt buffered = 25.obs;

  @override
  final RxInt duration = 120.obs;

  @override
  bool get enableBlock => false;

  @override
  bool get showViewPoints => false;

  @override
  PlayRepeat playRepeat = PlayRepeat.listOrder;
}

class _FakeVideoDetailController extends Fake implements VideoDetailController {
  _FakeVideoDetailController({
    PlPlayerController? plPlayerController,
    int initialCid = 1001,
  }) : plPlayerController = plPlayerController ?? _FakePlPlayerController(),
       cid = initialCid.obs;

  @override
  final InternalFinalCallback<void> onStart = InternalFinalCallback<void>(
    callback: () {},
  );

  @override
  final InternalFinalCallback<void> onDelete = InternalFinalCallback<void>(
    callback: () {},
  );

  @override
  bool get initialized => true;

  @override
  bool get isClosed => false;

  @override
  final PlPlayerController plPlayerController;

  @override
  int aid = 12345;

  @override
  String bvid = 'BV1xx411c7mD';

  @override
  final RxInt cid;

  @override
  final RxBool showDmTrendChart = false.obs;

  @override
  final Rx<LoadingState<List<double>>?> dmTrend =
      Rx<LoadingState<List<double>>?>(null);
}

class _StubHttpClientAdapter implements HttpClientAdapter {
  _StubHttpClientAdapter(this.handler);

  Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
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
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late HttpClientAdapter originalAdapter;
  late Transformer originalTransformer;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-s5-video-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.putAll(const <String, Object>{
      SettingBoxKey.buvid: 'wave-s5-video-buvid',
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
      SettingBoxKey.enableOnlineTotal: false,
    });
    Request();
    originalAdapter = Request.dio.httpClientAdapter;
    originalTransformer = Request.dio.transformer;
  });

  tearDownAll(() async {
    Request.dio.httpClientAdapter = originalAdapter;
    Request.dio.transformer = originalTransformer;
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  tearDown(() {
    Request.dio.httpClientAdapter = originalAdapter;
    Request.dio.transformer = originalTransformer;
    Accounts.accountMode[AccountType.main.index] = AnonymousAccount();
    Get.routing.args = null;
    Get.reset();
  });

  group('Wave S3 PlayerOverlayLayout OpacityLayer optimization', () {
    const minVideoHeight = 256.0;
    const videoHeight = 256.0;
    const width = 400.0;

    Future<void> pumpOverlay(
      WidgetTester tester, {
      required double height,
      required VoidCallback onPlay,
      required ValueChanged<double> onScrollRatioChanged,
    }) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: _VideoBoxConstraintHost(
              width: width,
              height: height,
              videoHeight: videoHeight,
              minVideoHeight: minVideoHeight,
              child: PlayerOverlayLayout(
                color: const Color(0xFF1E1E1E),
                onPlay: onPlay,
                onScrollRatioChanged: onScrollRatioChanged,
                leading: const SizedBox.expand(key: ValueKey('leading')),
                content: const Text('Pinned Title', key: ValueKey('content')),
                action: const SizedBox.expand(key: ValueKey('action')),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'at scrollRatio == 0.0 (invisible), paints cleanly with null layer and ignores taps',
      (tester) async {
        var playCalls = 0;
        final reportedRatios = <double>[];

        await pumpOverlay(
          tester,
          height: minVideoHeight, // 256.0 -> scrollRatio == 0.0
          onPlay: () => playCalls++,
          onScrollRatioChanged: reportedRatios.add,
        );

        expect(tester.takeException(), isNull);
        final renderObj = tester.renderObject<RenderBox>(
          find.byType(PlayerOverlayLayout),
        );
        expect(renderObj.debugLayer, isNull);
        expect(
          renderObj.paintsChild(
            tester.renderObject<RenderBox>(find.byKey(const ValueKey('content'))),
          ),
          isFalse,
        );

        // Invisible overlay must not intercept taps.
        await tester.tapAt(const Offset(200, 28));
        await tester.pump();
        expect(playCalls, 0);
      },
    );

    testWidgets(
      'at scrollRatio == 0.5 (mid-transition), pushes OpacityLayer with expected alpha',
      (tester) async {
        final reportedRatios = <double>[];

        await pumpOverlay(
          tester,
          height: 156.0, // (256 - 156) / (256 - 56) == 0.5
          onPlay: () {},
          onScrollRatioChanged: reportedRatios.add,
        );

        expect(tester.takeException(), isNull);
        expect(reportedRatios, <double>[0.5]);

        final renderObj = tester.renderObject<RenderBox>(
          find.byType(PlayerOverlayLayout),
        );
        expect(renderObj.debugLayer, isA<OpacityLayer>());
        expect((renderObj.debugLayer! as OpacityLayer).alpha, 128);
        expect(
          renderObj.paintsChild(
            tester.renderObject<RenderBox>(find.byKey(const ValueKey('content'))),
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'at scrollRatio == 1.0 (fully visible pinned header), paints directly with ZERO OpacityLayer (layer == null)',
      (tester) async {
        var playCalls = 0;
        final reportedRatios = <double>[];

        await pumpOverlay(
          tester,
          height: 56.0, // (256 - 56) / (256 - 56) == 1.0
          onPlay: () => playCalls++,
          onScrollRatioChanged: reportedRatios.add,
        );

        expect(tester.takeException(), isNull);
        expect(reportedRatios, <double>[1.0]);

        final renderObj = tester.renderObject<RenderBox>(
          find.byType(PlayerOverlayLayout),
        );
        // Zero-saveLayer fast path: layer MUST be null at full opacity.
        expect(renderObj.debugLayer, isNull);
        expect(
          renderObj.paintsChild(
            tester.renderObject<RenderBox>(find.byKey(const ValueKey('content'))),
          ),
          isTrue,
        );

        // Visible pinned header accepts taps and triggers onPlay.
        await tester.tapAt(const Offset(200, 28));
        await tester.pump();
        expect(playCalls, 1);
      },
    );

    testWidgets(
      'transitions 0.5 -> 1.0 -> 0.5 -> 0.0 cleanly without layer leaks and disposes safely',
      (tester) async {
        final reportedRatios = <double>[];

        // 0.5 -> OpacityLayer pushed
        await pumpOverlay(
          tester,
          height: 156.0,
          onPlay: () {},
          onScrollRatioChanged: reportedRatios.add,
        );
        final renderObj = tester.renderObject<RenderBox>(
          find.byType(PlayerOverlayLayout),
        );
        expect(renderObj.debugLayer, isA<OpacityLayer>());
        expect((renderObj.debugLayer! as OpacityLayer).alpha, 128);

        // 1.0 -> OpacityLayer cleared (null)
        await pumpOverlay(
          tester,
          height: 56.0,
          onPlay: () {},
          onScrollRatioChanged: reportedRatios.add,
        );
        expect(renderObj.debugLayer, isNull);

        // 0.5 -> OpacityLayer recreated cleanly
        await pumpOverlay(
          tester,
          height: 156.0,
          onPlay: () {},
          onScrollRatioChanged: reportedRatios.add,
        );
        expect(renderObj.debugLayer, isA<OpacityLayer>());
        expect((renderObj.debugLayer! as OpacityLayer).alpha, 128);

        // 0.0 -> OpacityLayer released cleanly (null)
        await pumpOverlay(
          tester,
          height: 256.0,
          onPlay: () {},
          onScrollRatioChanged: reportedRatios.add,
        );
        expect(renderObj.debugLayer, isNull);
        expect(reportedRatios, <double>[0.5, 1.0, 0.5, 0.0]);
        expect(tester.takeException(), isNull);

        // Unmount disposes TapGestureRecognizer and layer without errors.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Wave S BottomControl _ToolbarStatusVisibility optimization', () {
    testWidgets(
      'driving toolbarAnimCtr across 15 intermediate animation ticks rebuilds only on dismissed <-> non-dismissed flips',
      (tester) async {
        final animCtr = AnimationController(
          vsync: const TestVSync(),
          duration: const Duration(milliseconds: 300),
        );
        addTearDown(animCtr.dispose);

        final playerCtr = _FakePlPlayerController();
        final videoDetailCtr = _FakeVideoDetailController(
          plPlayerController: playerCtr,
        );

        var toolbarVisibilityRebuilds = 0;
        final prevDebugRebuild = debugOnRebuildDirtyWidget;
        debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
          prevDebugRebuild?.call(e, builtOnce);
          if (e.widget.runtimeType.toString() == '_ToolbarStatusVisibility') {
            toolbarVisibilityRebuilds++;
          }
        };
        addTearDown(() => debugOnRebuildDirtyWidget = prevDebugRebuild);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                child: BottomControl(
                  isFullScreen: false,
                  toolbarAnimCtr: animCtr,
                  controller: playerCtr,
                  videoDetailController: videoDetailCtr,
                  buildBottomControl: () => const SizedBox(height: 36),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        // Initially dismissed (0.0): ProgressBar is omitted.
        expect(find.byType(ProgressBar), findsNothing);

        // Drive forward 0.0 -> 1.0 across 15+ intermediate 20ms frames.
        toolbarVisibilityRebuilds = 0;
        unawaited(animCtr.forward());
        // First pump starts the ticker at t = 0ms; next 14 pumps step through
        // intermediate values (0.067 .. 0.933).
        await tester.pump();
        var intermediateTicks = 0;
        for (var i = 0; i < 14; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          if (animCtr.value > 0.0 && animCtr.value < 1.0) {
            intermediateTicks++;
          }
        }
        expect(intermediateTicks, greaterThanOrEqualTo(10));
        expect(animCtr.status, AnimationStatus.forward);
        expect(find.byType(ProgressBar), findsOneWidget);
        expect(toolbarVisibilityRebuilds, 1);

        // Final tick reaches 1.0 (forward -> completed): still 0 extra rebuilds.
        await tester.pump(const Duration(milliseconds: 40));
        expect(animCtr.status, AnimationStatus.completed);
        expect(find.byType(ProgressBar), findsOneWidget);
        // Rebuilt ONLY once (on dismissed -> forward), NOT on intermediate ticks or completed.
        expect(toolbarVisibilityRebuilds, 1);

        // Drive reverse 1.0 -> ~0.07 across 14 intermediate 20ms frames (still non-dismissed).
        toolbarVisibilityRebuilds = 0;
        unawaited(animCtr.reverse());
        await tester.pump();
        for (var i = 0; i < 14; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(animCtr.status, AnimationStatus.reverse);
        expect(animCtr.value, greaterThan(0.0));
        expect(find.byType(ProgressBar), findsOneWidget);
        expect(toolbarVisibilityRebuilds, 0);

        // Finish reverse to 0.0 (reverse -> dismissed): exactly 1 rebuild hides ProgressBar.
        await tester.pump(const Duration(milliseconds: 40));
        expect(animCtr.status, AnimationStatus.dismissed);
        expect(find.byType(ProgressBar), findsNothing);
        expect(toolbarVisibilityRebuilds, 1);
      },
    );

    testWidgets(
      'swapping toolbarAnimCtr detaches old listener and tracks the new AnimationController',
      (tester) async {
        final ctrA = AnimationController(
          vsync: const TestVSync(),
          duration: const Duration(milliseconds: 200),
        );
        final ctrB = AnimationController(
          vsync: const TestVSync(),
          duration: const Duration(milliseconds: 200),
          value: 1.0,
        );
        addTearDown(() {
          ctrA.dispose();
          ctrB.dispose();
        });

        final playerCtr = _FakePlPlayerController();
        final videoDetailCtr = _FakeVideoDetailController(
          plPlayerController: playerCtr,
        );

        Widget buildTree(AnimationController ctr) => MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: BottomControl(
                isFullScreen: false,
                toolbarAnimCtr: ctr,
                controller: playerCtr,
                videoDetailController: videoDetailCtr,
                buildBottomControl: () => const SizedBox(height: 36),
              ),
            ),
          ),
        );

        await tester.pumpWidget(buildTree(ctrA));
        expect(find.byType(ProgressBar), findsNothing);

        // Swap to completed ctrB -> ProgressBar becomes visible.
        await tester.pumpWidget(buildTree(ctrB));
        expect(find.byType(ProgressBar), findsOneWidget);

        var rebuildsFromOldCtr = 0;
        final prevDebugRebuild = debugOnRebuildDirtyWidget;
        debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
          prevDebugRebuild?.call(e, builtOnce);
          if (e.widget.runtimeType.toString() == '_ToolbarStatusVisibility') {
            rebuildsFromOldCtr++;
          }
        };
        addTearDown(() => debugOnRebuildDirtyWidget = prevDebugRebuild);

        // Driving detached ctrA must cause zero rebuilds.
        unawaited(ctrA.forward());
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 150));
        expect(rebuildsFromOldCtr, 0);
        expect(find.byType(ProgressBar), findsOneWidget);

        // Reversing active ctrB to dismissed hides ProgressBar.
        unawaited(ctrB.reverse());
        await tester.pumpAndSettle();
        expect(find.byType(ProgressBar), findsNothing);
      },
    );
  });

  group('Wave S PgcIntroController empty-episodes safety', () {
    test(
      'handles null and empty episodes cleanly in onInit, prevPlay, nextPlay, and queryVideoIntro',
      () {
        const tag = 'pgc_empty_episodes_test';
        Get.put<VideoDetailController>(
          _FakeVideoDetailController(),
          tag: tag,
        );

        for (final (caseIdx, pgcItem) in <PgcInfoModel>[
          PgcInfoModel(seasonId: 10, episodes: null, sections: null),
          PgcInfoModel(seasonId: 11, episodes: const [], sections: const []),
        ].indexed) {
          Get.routing.args = <String, dynamic>{
            'heroTag': tag,
            'seasonId': pgcItem.seasonId,
            'epId': 99,
            'videoType': VideoType.pugv, // avoids network in _onGetPgcInfo
            'pgcItem': pgcItem,
          };

          final controller = Get.put(
            PgcIntroController(),
            tag: 'pgc_case_$caseIdx',
          );

          expect(controller.episodes, isEmpty);
          expect(controller.hasEpisodes, isFalse);
          expect(controller.prevPlay(), isFalse);
          expect(controller.nextPlay(), isFalse);
          expect(controller.queryVideoIntro, returnsNormally);

          Get.delete<PgcIntroController>(tag: 'pgc_case_$caseIdx');
        }
      },
    );

    test(
      'section episodeType guards out-of-bounds sectionIndex without RangeError',
      () {
        const tag = 'pgc_section_oob_test';
        Get.put<VideoDetailController>(
          _FakeVideoDetailController(),
          tag: tag,
        );

        Get.routing.args = <String, dynamic>{
          'heroTag': tag,
          'seasonId': 20,
          'epId': 200,
          'videoType': VideoType.pugv,
          'sectionIndex': 5,
          'pgcItem': PgcInfoModel(
            seasonId: 20,
            sections: <Section>[Section(episodes: const [])],
          ),
        };

        final controller = Get.put(PgcIntroController(), tag: 'pgc_oob');
        expect(controller.episodes, isEmpty);
        expect(controller.prevPlay(), isFalse);
        expect(controller.nextPlay(), isFalse);
        expect(controller.queryVideoIntro, returnsNormally);
      },
    );
  });

  group('Wave R2 Vote panel ValueNotifier clean disposal', () {
    Map<String, dynamic> voteInfoPayload() => <String, dynamic>{
      'code': 0,
      'data': <String, dynamic>{
        'my_votes': <int>[],
        'vote_info': <String, dynamic>{
          'vote_id': 42,
          'title': '测试投票标题',
          'desc': '投票说明',
          'choice_cnt': 1,
          'end_time':
              DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
          'join_num': 10,
          'type': 0,
          'options': <Map<String, dynamic>>[
            <String, dynamic>{'opt_idx': 1, 'opt_desc': '选项一', 'cnt': 6},
            <String, dynamic>{'opt_idx': 2, 'opt_desc': '选项二', 'cnt': 4},
          ],
        },
      },
    };

    testWidgets(
      'showVoteDialog updates selection cleanly and disposes ValueNotifiers on dismissal',
      (tester) async {
        Request.dio.transformer = SyncTransformer();
        Request.dio.httpClientAdapter = _StubHttpClientAdapter((options) async {
          if (options.path == Api.voteInfo) {
            return _jsonResponse(voteInfoPayload());
          }
          return _jsonResponse(const <String, dynamic>{'code': 0, 'data': null});
        });

        late BuildContext hostContext;
        await tester.pumpWidget(
          MaterialApp(
            builder: FlutterSmartDialog.init(),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        final dialogFuture = showVoteDialog(hostContext, 42);
        await tester.pumpAndSettle();
        await dialogFuture;

        expect(find.text('测试投票标题'), findsOneWidget);
        expect(find.text('选项一'), findsOneWidget);
        expect(find.text('选项二'), findsOneWidget);
        expect(find.text('0 / 1'), findsOneWidget);

        // Vote button is disabled until an option is selected.
        expect(
          tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
          isNull,
        );

        // Select option 1 -> counter 1 / 1 and button enabled.
        await tester.tap(find.text('选项一'));
        await tester.pump();
        expect(find.text('1 / 1'), findsOneWidget);
        expect(
          tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
          isNotNull,
        );

        // Select option 2 with maxCnt == 1 -> cleanly replaces option 1.
        await tester.tap(find.text('选项二'));
        await tester.pump();
        expect(find.text('1 / 1'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Dismiss dialog -> disposes groupValue and followeeVote cleanly.
        Navigator.of(hostContext).pop();
        await tester.pumpAndSettle();
        expect(find.text('测试投票标题'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ignores late followeeVotes response arriving after dialog disposal without writing to disposed ValueNotifier',
      (tester) async {
        Request.dio.transformer = SyncTransformer();
        final followeeCompleter = Completer<ResponseBody>();
        Request.dio.httpClientAdapter = _StubHttpClientAdapter((options) {
          if (options.path == Api.voteInfo) {
            return Future<ResponseBody>.value(_jsonResponse(voteInfoPayload()));
          }
          if (options.path == Api.followeeVotes) {
            return followeeCompleter.future;
          }
          return Future<ResponseBody>.value(
            _jsonResponse(const <String, dynamic>{'code': 0, 'data': null}),
          );
        });

        // Simulate logged-in main account so _VotePanelState.initState fetches followeeVotes.
        Accounts.accountMode[AccountType.main.index] = LoginAccount(
          cookieJar: DefaultCookieJar(),
          buvid: 'vote-test-buvid',
        );

        late BuildContext hostContext;
        await tester.pumpWidget(
          MaterialApp(
            builder: FlutterSmartDialog.init(),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        final dialogFuture = showVoteDialog(hostContext, 42);
        await tester.pumpAndSettle();
        await dialogFuture;

        expect(find.text('测试投票标题'), findsOneWidget);

        // Dismiss dialog while followeeVotes is still in flight.
        Navigator.of(hostContext).pop();
        await tester.pumpAndSettle();

        // Complete late response after dispose() -> must NOT throw disposed ValueNotifier error.
        followeeCompleter.complete(
          _jsonResponse(const <String, dynamic>{
            'code': 0,
            'data': <String, dynamic>{'votes': <Object?>[]},
          }),
        );
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
