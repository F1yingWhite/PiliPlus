import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/common/widgets/gesture/mouse_interactive_viewer.dart';
import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/scaffold/bottom_sheet.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/pages/live_room/widgets/live_player_layout.dart';
import 'package:PiliPlus/pages/save_panel/view.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/services/shutdown_timer_service.dart';
import 'package:flutter/gestures.dart'
    show ScaleGestureRecognizer, TapGestureRecognizer;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

// Directly import local OHOS plugin implementations under ohos_plugins/ so
// both root `flutter analyze` and `.ohos_ephemeral` `flutter test` exercise
// the HarmonyOS implementations directly.
// ignore_for_file: avoid_relative_lib_imports
import '../../ohos_plugins/bili_harmony_native/lib/src/harmony_player_bridge.dart';
import '../../ohos_plugins/file_picker/lib/src/file_picker_ohos.dart';
import '../../ohos_plugins/media_kit/lib/src/player/ohos_player_channel.dart';
import '../../ohos_plugins/saver_gallery/lib/src/saver_gallery_ohos.dart';

Directory _resolveRepoRoot() {
  var dir = Directory.current.absolute;
  while (true) {
    final gitPath = '${dir.path}${Platform.pathSeparator}.git';
    if (Directory(gitPath).existsSync() || File(gitPath).existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      return Directory.current.absolute;
    }
    dir = parent;
  }
}

File _resolveRepoFile(String relativePath) {
  final root = _resolveRepoRoot();
  final normalized = relativePath.replaceAll('/', Platform.pathSeparator);
  final file = File('${root.path}${Platform.pathSeparator}$normalized');
  if (file.existsSync()) {
    return file;
  }
  fail(
    'Could not locate repo file "$relativePath" under repo root ${root.path}',
  );
}

String _readRepoFile(String relativePath) =>
    _resolveRepoFile(relativePath).readAsStringSync().replaceAll('\r\n', '\n');

String _extractBlock(String source, String startMarker, String endMarker) {
  final startIdx = source.indexOf(startMarker);
  expect(
    startIdx,
    isNonNegative,
    reason: 'Missing start marker "$startMarker"',
  );
  final endIdx = source.indexOf(endMarker, startIdx + startMarker.length);
  expect(
    endIdx,
    greaterThan(startIdx),
    reason: 'Missing end marker "$endMarker" after "$startMarker"',
  );
  return source.substring(startIdx, endIdx + endMarker.length);
}

class _FakePlayer extends Fake implements Player {}

class _FakePlPlayerController extends Fake implements PlPlayerController {
  _FakePlPlayerController({
    this.videoPlayerController,
    double initialVolume = 0.5,
    bool initialMuted = false,
  }) : volume = initialVolume.obs,
       isMuted = initialMuted;

  @override
  bool isLive = false;

  @override
  final Player? videoPlayerController;

  @override
  final RxBool isFullScreen = false.obs;

  @override
  final RxBool controlsLock = false.obs;

  @override
  final RxBool showControls = false.obs;

  @override
  final RxBool longPressStatus = false.obs;

  @override
  final RxBool isSeeking = false.obs;

  @override
  final RxBool enableShowDanmaku = true.obs;

  @override
  final RxBool enableShowLiveDanmaku = true.obs;

  @override
  RxBool get enableShowDanmakuAdaptive =>
      isLive ? enableShowLiveDanmaku : enableShowDanmaku;

  @override
  final RxDouble volume;

  @override
  double get maxVolume => 1.0;

  @override
  bool isMuted;

  @override
  bool isDesktopPip = false;

  @override
  bool get tempPlayerConf => true;

  @override
  Timer? longPressTimer;

  int cancelLongPressTimerCalls = 0;
  int setLongPressStatusCalls = 0;
  int onSeekEndCalls = 0;
  int triggerFullScreenCalls = 0;
  int onDoubleTapCenterCalls = 0;
  int onLockControlCalls = 0;
  int setVolumeCalls = 0;
  int setVolumeCappedCalls = 0;

  @override
  void cancelLongPressTimer() {
    cancelLongPressTimerCalls++;
    longPressTimer?.cancel();
    longPressTimer = null;
  }

  @override
  Future<void> setLongPressStatus(bool val) async {
    setLongPressStatusCalls++;
    longPressStatus.value = val;
  }

  @override
  void onSeekEnd() {
    onSeekEndCalls++;
    isSeeking.value = false;
  }

  @override
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async {
    triggerFullScreenCalls++;
    isFullScreen.value = status;
  }

  @override
  Future<void> onDoubleTapCenter() async {
    onDoubleTapCenterCalls++;
  }

  @override
  void onLockControl(bool val) {
    onLockControlCalls++;
    controlsLock.value = val;
  }

  @override
  Future<void> setVolume(double volumeNew, {bool showIndicator = true}) async {
    setVolumeCalls++;
    volume.value = volumeNew;
  }

  @override
  Future<void> setVolumeCapped(Player? player, double volume) async {
    setVolumeCappedCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Wave AW1: Wave AV Adversarial Fixes', () {
    test(
      'HarmonyPlayerBridge.events (_CachedEventStream) recovers cleanly after onCancel, upstream onDone, and upstream onError',
      () async {
        const eventChannelName = 'com.piliplus.harmony/player/events';
        const eventMethodChannel = MethodChannel(eventChannelName);
        var listenCount = 0;
        var cancelCount = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(eventMethodChannel, (
              MethodCall call,
            ) async {
              if (call.method == 'listen') listenCount++;
              if (call.method == 'cancel') cancelCount++;
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(eventMethodChannel, null);
        });

        Future<void> emitNativeMap(Map<String, Object?> payload) async {
          final bytes = const StandardMethodCodec().encodeSuccessEnvelope(
            payload,
          );
          await TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .handlePlatformMessage(eventChannelName, bytes, (_) {});
          await Future<void>.delayed(Duration.zero);
        }

        // 1. First listener subscribes, receives an event, then cancels (onCancel).
        final batch1 = <Map<String, Object?>>[];
        final sub1 = HarmonyPlayerBridge.events.listen(batch1.add);
        await Future<void>.delayed(Duration.zero);
        await emitNativeMap(const <String, Object?>{'seq': 1});
        expect(batch1, <Map<String, Object?>>[
          const <String, Object?>{'seq': 1},
        ]);
        await sub1.cancel();
        await Future<void>.delayed(Duration.zero);
        expect(cancelCount, greaterThanOrEqualTo(1));

        // 2. Re-subscribing after onCancel MUST NOT get a closed stream!
        final batch2 = <Map<String, Object?>>[];
        var batch2Done = false;
        final sub2 = HarmonyPlayerBridge.events.listen(
          batch2.add,
          onDone: () => batch2Done = true,
        );
        await Future<void>.delayed(Duration.zero);
        expect(batch2Done, isFalse);
        await emitNativeMap(const <String, Object?>{'seq': 2});
        expect(batch2, <Map<String, Object?>>[
          const <String, Object?>{'seq': 2},
        ]);

        // 3. Upstream emits onDone (null platform message) -> closes sub2 and clears cache.
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(eventChannelName, null, (_) {});
        await Future<void>.delayed(Duration.zero);
        expect(batch2Done, isTrue);
        await sub2.cancel();

        // 4. Re-subscribing after upstream onDone MUST still receive new events!
        final batch3 = <Map<String, Object?>>[];
        var batch3Done = false;
        final sub3 = HarmonyPlayerBridge.events.listen(
          batch3.add,
          onDone: () => batch3Done = true,
        );
        await Future<void>.delayed(Duration.zero);
        expect(batch3Done, isFalse);
        await emitNativeMap(const <String, Object?>{'seq': 3});
        expect(batch3, <Map<String, Object?>>[
          const <String, Object?>{'seq': 3},
        ]);

        // 5. Upstream emits onError -> clears cache and closes sub3 cleanly.
        final errBytes = const StandardMethodCodec().encodeErrorEnvelope(
          code: 'TRANSIENT',
          message: 'native event error',
        );
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(eventChannelName, errBytes, (_) {});
        await Future<void>.delayed(Duration.zero);
        expect(batch3Done, isTrue);
        await sub3.cancel();

        // 6. Re-subscribing after upstream onError MUST still receive new events!
        final batch4 = <Map<String, Object?>>[];
        var batch4Done = false;
        final sub4 = HarmonyPlayerBridge.events.listen(
          batch4.add,
          onDone: () => batch4Done = true,
        );
        addTearDown(sub4.cancel);
        await Future<void>.delayed(Duration.zero);
        expect(batch4Done, isFalse);
        await emitNativeMap(const <String, Object?>{'seq': 4});
        expect(batch4, <Map<String, Object?>>[
          const <String, Object?>{'seq': 4},
        ]);
        expect(listenCount, greaterThanOrEqualTo(4));
      },
    );

    test(
      'ohos_player_channel.dart sets cancelOnError: true, clears _nativeEventsSub in onError, and catches cancel errors',
      () async {
        final src = _readRepoFile(
          'ohos_plugins/media_kit/lib/src/player/ohos_player_channel.dart',
        );
        final ensureBlock = _extractBlock(
          src,
          'static void _ensureNativeEventsSubscription() {',
          'static void _stopNativeEventsSubscription() {',
        );
        expect(ensureBlock, contains('onError: (Object error) {'));
        expect(ensureBlock, contains('_nativeEventsSub = null;'));
        expect(ensureBlock, contains('cancelOnError: true,'));

        final stopBlock = _extractBlock(
          src,
          'static void _stopNativeEventsSubscription() {',
          'static Stream<Map<String, Object?>> get events {',
        );
        expect(stopBlock, contains('cancelFuture.catchError((Object _) {})'));

        // Behavioral verification: after an EventChannel error, calling
        // OhosPlayerChannel.events re-subscribes and receives new events.
        const eventChannelName = 'com.piliplus.harmony/player/events';
        const eventMethodChannel = MethodChannel(eventChannelName);
        var listenCount = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(eventMethodChannel, (
              MethodCall call,
            ) async {
              if (call.method == 'listen') listenCount++;
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(eventMethodChannel, null);
        });

        final events = <Map<String, Object?>>[];
        final sub = OhosPlayerChannel.events.listen(events.add);
        addTearDown(sub.cancel);
        await Future<void>.delayed(Duration.zero);

        final errBytes = const StandardMethodCodec().encodeErrorEnvelope(
          code: 'ERR',
          message: 'transient',
        );
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(eventChannelName, errBytes, (_) {});
        await Future<void>.delayed(Duration.zero);

        // Bounded EventChannel reconnect timer (initial 250ms backoff) must
        // re-establish the native subscription cleared by onError.
        await Future<void>.delayed(const Duration(milliseconds: 320));
        final _ = OhosPlayerChannel.events;
        await Future<void>.delayed(Duration.zero);
        expect(listenCount, greaterThanOrEqualTo(2));

        final okBytes = const StandardMethodCodec().encodeSuccessEnvelope(
          const <String, Object?>{'type': 'state', 'recovered': true},
        );
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(eventChannelName, okBytes, (_) {});
        await Future<void>.delayed(Duration.zero);
        expect(events, <Map<String, Object?>>[
          const <String, Object?>{'type': 'state', 'recovered': true},
        ]);
      },
    );

    test(
      'match_info renders a single HttpError when infoState is Error and resets loadingState cleanly with _isFetchingInfo guard',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/match_info/controller.dart');
        expect(ctrlSrc, contains('bool _isFetchingInfo = false;'));
        final fetchBlock = _extractBlock(
          ctrlSrc,
          'Future<void> getMatchInfo() async {',
          '@override\n  Future<void> onRefresh()',
        );
        expect(fetchBlock, contains('if (_isFetchingInfo) return;'));
        expect(fetchBlock, contains('_isFetchingInfo = true;'));
        expect(
          fetchBlock,
          contains(
            'if (infoState.value is Error) {\n        infoState.value = LoadingState.loading();\n      }',
          ),
        );
        expect(
          fetchBlock,
          contains(
            'if (loadingState.value is Error) {\n        loadingState.value = LoadingState.loading();\n      }',
          ),
        );
        expect(fetchBlock, contains('finally {\n      _isFetchingInfo = false;'));

        final viewSrc = _readRepoFile('lib/pages/match_info/view.dart');
        final sliversBlock = _extractBlock(
          viewSrc,
          'slivers: [',
          'Widget _buildInfo(',
        );
        expect(
          sliversBlock,
          contains(
            'controller.infoState.value is Error\n                      ? const SliverToBoxAdapter()\n                      : buildReplyHeader()',
          ),
        );
        expect(
          sliversBlock,
          contains(
            'controller.infoState.value is Error\n                      ? const SliverToBoxAdapter()\n                      : replyList(controller.loadingState.value)',
          ),
        );
      },
    );

    test(
      'file_picker_ohos incrementally decodes valid UTF-8 %XX sequences while preserving invalid percent bytes literally',
      () async {
        const mediaExportChannel = MethodChannel(
          'com.piliplus.harmony/media_export',
        );
        const uri1 = 'file://docs/tmp/%20%AB.mp4';
        const uri2 = 'file://docs/tmp/%AB%E4%B8%AD.mp4';

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(mediaExportChannel, (
              MethodCall call,
            ) async {
              if (call.method == 'pickFiles') {
                return <Object?>[uri1, uri2];
              }
              if (call.method == 'saveBytesWithPicker') {
                return uri2;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(mediaExportChannel, null);
        });

        final picked = await FilePicker.pickFiles();
        expect(picked, hasLength(2));
        final expectedPath1 = Uri.file('/tmp/ %AB.mp4', windows: false)
            .toFilePath(windows: false);
        final expectedPath2 = Uri.file('/tmp/%AB中.mp4', windows: false)
            .toFilePath(windows: false);
        expect(picked[0].path, expectedPath1);
        expect(picked[0].name, ' %AB.mp4');
        expect(picked[1].path, expectedPath2);
        expect(picked[1].name, '%AB中.mp4');

        final saved = await FilePicker.saveFile(
          fileName: '%AB中.mp4',
          bytes: Uint8List.fromList(const <int>[1, 2]),
        );
        expect(saved, isNotNull);
        expect(saved!.toFilePath(windows: false), '/tmp/%AB中.mp4');
      },
    );

    test(
      'saver_gallery_ohos incrementally decodes valid UTF-8 %XX sequences while preserving invalid percent bytes literally',
      () async {
        final expectedPath1 = Uri.file('/tmp/ %AB.png', windows: false)
            .toFilePath(windows: false);
        final expectedPath2 = Uri.file('/tmp/%AB中.png', windows: false)
            .toFilePath(windows: false);

        final res1 = await SaverGallery.saveFile(
          filePath: 'file://docs/tmp/%20%AB.png',
          fileName: 'a.png',
        );
        expect(res1.isSuccess, isFalse);
        expect(res1.errorMessage, 'File does not exist: $expectedPath1');

        final res2 = await SaverGallery.saveFile(
          filePath: 'file://docs/tmp/%AB%E4%B8%AD.png',
          fileName: 'b.png',
        );
        expect(res2.isSuccess, isFalse);
        expect(res2.errorMessage, 'File does not exist: $expectedPath2');
      },
    );

    test(
      'http/login.dart _setCookieSplitRegExp splits folded Set-Cookie headers only at cookie boundaries and never inside Expires dates',
      () {
        final src = _readRepoFile('lib/http/login.dart');
        expect(
          src,
          contains(
            "static final RegExp _setCookieSplitRegExp = RegExp(r',(?=[^;,]+?=)');",
          ),
        );

        final re = RegExp(r',(?=[^;,]+?=)');
        const foldedHeader =
            'SESSDATA=abc123; Expires=Wed, 21 Oct 2026 07:28:00 GMT; Path=/, '
            'DedeUserID=123; Expires=Thu, 22 Oct 2026 07:28:00 GMT; Path=/, '
            'bili_jct=xyz789; HttpOnly';

        final parts = foldedHeader.split(re);
        expect(parts, hasLength(3));
        expect(
          parts[0],
          'SESSDATA=abc123; Expires=Wed, 21 Oct 2026 07:28:00 GMT; Path=/',
        );
        expect(
          parts[1].trim(),
          'DedeUserID=123; Expires=Thu, 22 Oct 2026 07:28:00 GMT; Path=/',
        );
        expect(parts[2].trim(), 'bili_jct=xyz789; HttpOnly');

        // Also test the exact snippet from the spec.
        const specHeader =
            'Expires=Wed, 21 Oct 2026 07:28:00 GMT, DedeUserID=123; Path=/';
        final specParts = specHeader.split(re);
        expect(specParts, hasLength(2));
        expect(specParts[0], 'Expires=Wed, 21 Oct 2026 07:28:00 GMT');
        expect(specParts[1].trim(), 'DedeUserID=123; Path=/');
      },
    );
  });

  group(
    'Wave AW2: ProgressBar, ToolbarAnim, Pinch-to-Zoom, Subtitle & LongPress',
    () {
      testWidgets(
        'ProgressBar fires onDragCancel when horizontal drag is cancelled or widget unmounts mid-drag',
        (WidgetTester tester) async {
          var dragStarts = 0;
          var dragEnds = 0;
          var dragCancels = 0;
          var seeks = 0;

          Widget buildBar({bool allowDrag = true}) {
            return Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox(
                  width: 300,
                  height: 40,
                  child: ProgressBar(
                    progress: 30,
                    total: 120,
                    buffered: 60,
                    barHeight: 4,
                    baseBarColor: Colors.grey,
                    progressBarColor: Colors.blue,
                    bufferedBarColor: Colors.lightBlue,
                    thumbColor: Colors.blue,
                    thumbGlowColor: Colors.blueAccent,
                    thumbRadius: 8,
                    thumbGlowRadius: 16,
                    onDragStart: allowDrag ? (_) => dragStarts++ : null,
                    onDragEnd: () => dragEnds++,
                    onDragCancel: () => dragCancels++,
                    onSeek: (_) => seeks++,
                  ),
                ),
              ),
            );
          }

          await tester.pumpWidget(buildBar());
          final center = tester.getCenter(find.byType(ProgressBar));

          // Case 1: Drag start then disabling onDragStart mid-drag triggers _onDragCancel.
          final gesture1 = await tester.startGesture(center);
          await gesture1.moveBy(const Offset(40, 0));
          await tester.pump();
          expect(dragStarts, 1);

          await tester.pumpWidget(buildBar(allowDrag: false));
          await tester.pump();
          expect(dragCancels, 1);
          expect(dragEnds, 0);
          expect(seeks, 0);
          await gesture1.up();

          // Case 2: Drag start then unmount mid-drag -> RenderProgressBar.dispose invokes onDragCancel.
          await tester.pumpWidget(buildBar(allowDrag: true));
          final gesture2 = await tester.startGesture(center);
          await gesture2.moveBy(const Offset(30, 0));
          await tester.pump();
          expect(dragStarts, 2);

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          expect(dragCancels, 2);
          expect(dragEnds, 0);
          expect(seeks, 0);

          await gesture2.up();
        },
      );

      test(
        'bottom_control.dart wires onDragCancel to reset hoverDx & onSeekEnd; time_battery_mixin.dart syncs initial toolbarAnimCtr.value',
        () {
          final bottomSrc = _readRepoFile(
            'lib/plugin/pl_player/widgets/bottom_control.dart',
          );
          final cancelBlock = _extractBlock(
            bottomSrc,
            'void onDragCancel() {',
            'void onSeek(',
          );
          expect(cancelBlock, contains('..hoverDx = null'));
          expect(cancelBlock, contains('..onSeekEnd()'));
          expect(bottomSrc, contains('onDragCancel: onDragCancel,'));

          final mixinSrc = _readRepoFile(
            'lib/pages/video/widgets/time_battery_mixin.dart',
          );
          final initBlock = _extractBlock(
            mixinSrc,
            'void initState() {',
            '@override\n  void dispose() {',
          );
          expect(
            initBlock,
            contains(
              'toolbarAnimCtr.value =\n        plPlayerController.showControls.rawValue &&\n            !plPlayerController.controlsLock.rawValue\n        ? 1.0\n        : 0.0;',
            ),
          );
        },
      );

      testWidgets(
        'MouseInteractiveViewer tracks _activePointers/_hadMultiPointer/_ignoreSinglePointer and suppresses stray single-pointer pan after pinch release',
        (WidgetTester tester) async {
          final src = _readRepoFile(
            'lib/common/widgets/gesture/mouse_interactive_viewer.dart',
          );
          expect(src, contains('final Set<int> _activePointerIds = <int>{};'));
          expect(src, contains('bool _hadMultiPointer = false;'));
          expect(src, contains('bool _ignoreSinglePointer = false;'));
          expect(src, contains('_ignoreSinglePointer = _hadMultiPointer;'));

          final recognizer = ScaleGestureRecognizer();
          final competingTap = TapGestureRecognizer()..onTap = () {};
          final transformer = TransformationController();
          final childKey = GlobalKey();
          addTearDown(() {
            recognizer.dispose();
            competingTap.dispose();
            transformer.dispose();
          });

          var panStarts = 0;
          var panUpdates = 0;
          var panEnds = 0;

          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox(
                  width: 300,
                  height: 200,
                  child: MouseInteractiveViewer(
                    childKey: childKey,
                    transformationController: transformer,
                    scaleGestureRecognizer: recognizer,
                    onPointerDown: (event) {
                      competingTap.addPointer(event);
                      recognizer.addPointer(event);
                    },
                    onPanStart: (_) => panStarts++,
                    onPanUpdate: (_) => panUpdates++,
                    onPanEnd: (_) => panEnds++,
                    onScaleUpdate: (_) {},
                    child: SizedBox(
                      key: childKey,
                      width: 300,
                      height: 200,
                    ),
                  ),
                ),
              ),
            ),
          );

          final rect = tester.getRect(find.byType(MouseInteractiveViewer));
          // Two-finger pinch then release one finger while dragging remaining finger:
          final p1 = await tester.startGesture(
            rect.center - const Offset(30, 0),
          );
          final p2 = await tester.startGesture(
            rect.center + const Offset(30, 0),
          );
          await p1.moveBy(const Offset(-20, 0));
          await p2.moveBy(const Offset(20, 0));
          await tester.pump();

          // Release second finger; remaining single-finger movement must NOT trigger pan callbacks!
          await p2.up();
          await tester.pump();
          await p1.moveBy(const Offset(25, 0));
          await tester.pump();
          await p1.up();
          await tester.pump();

          expect(panStarts, 0);
          expect(panUpdates, 0);
          expect(panEnds, 0);

          // After all pointers lift, a normal single-finger pan works cleanly.
          final p3 = await tester.startGesture(rect.center);
          await p3.moveBy(const Offset(30, 0));
          await tester.pump();
          await p3.up();
          await tester.pump();

          expect(panStarts, 1);
          expect(panUpdates, greaterThanOrEqualTo(1));
          expect(panEnds, 1);
        },
      );

      test(
        'pl_player/view/view.dart resets subtitle padding unconditionally when hidden, gates on vttSubtitlesIndex > 0, wraps SubtitleView in ViewSafeArea and reactive IgnorePointer',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/view/view.dart');
          final controlBlock = _extractBlock(
            src,
            'void _onControlChanged(bool val) {',
            'void _adjustSubPaddingIfNeeded() {',
          );
          expect(
            controlBlock,
            contains('if (!visible) {\n      _resetSubPaddingIfNeeded();\n      return;\n    }'),
          );
          expect(
            controlBlock,
            contains('if (controller.vttSubtitlesIndex.value > 0)'),
          );
          expect(src, contains('StreamSubscription? _subtitleIndexListener;'));
          expect(src, contains('_subtitleIndexListener?.cancel();'));

          final subBlock = _extractBlock(
            src,
            'if (!isLive)\n          Positioned.fill(',
            'if (plPlayerController.enableTapDm)',
          );
          expect(subBlock, contains('ViewSafeArea.only('));
          expect(
            subBlock,
            contains(
              'Obx(\n                () => IgnorePointer(\n                  ignoring:\n                      !plPlayerController.enableDragSubtitle ||\n                      plPlayerController.controlsLock.value,',
            ),
          );
          expect(subBlock, contains('SubtitleView('));
        },
      );

      test(
        'pl_player/view/view.dart cancels long-press & active gesture on background lifecycle and resets isPosAllowed on mouse pointer down',
        () {
          final src = _readRepoFile('lib/plugin/pl_player/view/view.dart');
          final lifecycleBlock = _extractBlock(
            src,
            'void didChangeAppLifecycleState(AppLifecycleState state) {',
            'void _cancelActiveGesture() {',
          );
          expect(
            lifecycleBlock,
            contains(
              'if (state == .paused || state == .detached) {\n      if (plPlayerController.longPressStatus.value) {\n        plPlayerController.setLongPressStatus(false);\n      }\n      _cancelActiveGesture();\n    }',
            ),
          );

          final cancelBlock = _extractBlock(
            src,
            'void _cancelActiveGesture() {',
            'void _enqueueBrightnessIpc(',
          );
          expect(cancelBlock, contains('case .horizontal:'));
          expect(cancelBlock, contains('..onSeekEnd()'));
          expect(cancelBlock, contains('_gestureType = null;'));
          expect(cancelBlock, contains('_pendingFullScreenToggle = null;'));

          final pointerDownBlock = _extractBlock(
            src,
            'void _onPointerDown(PointerDownEvent event) {',
            'void _onPointerUp(PointerUpEvent event) {',
          );
          expect(
            pointerDownBlock,
            contains(
              '_scaleGestureRecognizer.isPosAllowed = true;\n      _scaleGestureRecognizer.addPointer(event);',
            ),
          );

          final pointerCancelBlock = _extractBlock(
            src,
            'void _onPointerCancel(PointerCancelEvent event) {',
            'void _onPointerPanZoomUpdate(',
          );
          expect(
            pointerCancelBlock,
            contains('if (plPlayerController.longPressStatus.value)'),
          );
        },
      );
    },
  );

  group('Wave AW3: Fullscreen, Stacked Dispose, PlayerFocus & LiveRoom', () {
    test(
      'fullscreen.dart supports {bool force = false} and pl_player/controller.dart tracks _didChangeOrientationInFs with vertical fullscreen tilt guard',
      () {
        final fsSrc = _readRepoFile('lib/plugin/pl_player/utils/fullscreen.dart');
        expect(fsSrc, contains('bool force = false,'));
        expect(fsSrc, contains('Future<void>? portraitUpMode({bool force = false})'));
        expect(fsSrc, contains('Future<void>? portraitDownMode({bool force = false})'));
        expect(fsSrc, contains('Future<void>? landscapeLeftMode({bool force = false})'));
        expect(fsSrc, contains('Future<void>? landscapeRightMode({bool force = false})'));
        expect(fsSrc, contains('Future<void>? fullMode({bool force = false})'));
        expect(fsSrc, contains('Future<void>? hideSystemBar({bool force = false})'));
        expect(fsSrc, contains('Future<void>? showSystemBar({bool force = false})'));

        final ctrlSrc = _readRepoFile('lib/plugin/pl_player/controller.dart');
        expect(ctrlSrc, contains('bool _didChangeOrientationInFs = false;'));

        final oriBlock = _extractBlock(
          ctrlSrc,
          'void _onOrientationChanged(OrientationParams param) {',
          'PlPlayerController._() {',
        );
        expect(
          oriBlock,
          contains(
            'if (!horizontalScreen &&\n              isFullScreen &&\n              (_isVertical || mode == .vertical)) {\n            return;\n          }\n          if (isFullScreen) _didChangeOrientationInFs = true;',
          ),
        );

        final fsBlock = _extractBlock(
          ctrlSrc,
          'Future<void> triggerFullScreen({',
          'void setPlayRepeat(PlayRepeat type)',
        );
        expect(fsBlock, contains('_didChangeOrientationInFs = false;'));
        expect(fsBlock, contains('await hideSystemBar(force: true);'));
        expect(fsBlock, contains('await showSystemBar(force: true);'));
        expect(
          fsBlock,
          contains('if (orientation == null && mode == .none && !didChangeOrientation)'),
        );
        expect(fsBlock, contains('await resetScreenRotation(force: true);'));
      },
    );

    test(
      'pl_player/controller.dart resets fullscreen/lock/showControls/audioOnly on stacked dispose() and guards subtitleStrokeWidth > 0',
      () {
        final ctrlSrc = _readRepoFile('lib/plugin/pl_player/controller.dart');
        final disposeBlock = _extractBlock(
          ctrlSrc,
          'void dispose() {',
          '_playerCount = 0;',
        );
        expect(disposeBlock, contains('if (!_isCloseAll && _playerCount > 1) {'));
        expect(disposeBlock, contains('_didChangeOrientationInFs = false;'));
        expect(disposeBlock, contains('resetScreenRotation(force: true);'));
        expect(
          disposeBlock,
          contains(
            'if (isFullScreen.value) {\n        showSystemBar(force: true);\n        _setFullScreen(false);',
          ),
        );
        expect(
          disposeBlock,
          contains(
            'if (wasFullScreen) {\n      showSystemBar(force: true);\n      _setFullScreen(false);\n    }',
          ),
        );
        expect(disposeBlock, contains('controlsLock.value = false;'));
        expect(disposeBlock, contains('showControls.value = false;'));
        expect(disposeBlock, contains('onlyPlayAudio.value = false;'));

        final subConfigBlock = _extractBlock(
          ctrlSrc,
          'SubtitleViewConfiguration get getSubConfig {',
          'void updateSubtitleStyle() {',
        );
        expect(
          subConfigBlock,
          contains('strokeStyle: subtitleBgOpacity == 0 && subtitleStrokeWidth > 0'),
        );
      },
    );

    testWidgets(
      'PlayerFocus ends seek on focus loss, enforces controlsLock allowlist (Escape/KeyF/KeyL), and clears isMuted on volume up',
      (WidgetTester tester) async {
        final fakeCtr = _FakePlPlayerController(
          videoPlayerController: _FakePlayer(),
          initialVolume: 0.5,
          initialMuted: true,
        );
        fakeCtr.isSeeking.value = true;
        fakeCtr.isFullScreen.value = true;
        fakeCtr.controlsLock.value = true;

        final externalFocus = FocusNode();
        addTearDown(externalFocus.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Column(
              children: [
                Focus(
                  focusNode: externalFocus,
                  child: const SizedBox(width: 10, height: 10),
                ),
                PlayerFocus(
                  plPlayerController: fakeCtr,
                  onSendDanmaku: () {},
                  child: const SizedBox(width: 100, height: 100),
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        // While locked: Space and KeyD must be blocked.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
        expect(fakeCtr.onDoubleTapCenterCalls, 0);
        expect(fakeCtr.enableShowDanmaku.value, isTrue);

        // KeyF is in the controlsLock allowlist: exits fullscreen and unlocks.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
        expect(fakeCtr.triggerFullScreenCalls, 1);
        expect(fakeCtr.controlsLock.value, isFalse);

        // Re-lock in fullscreen and verify KeyL is in allowlist.
        fakeCtr.isFullScreen.value = true;
        fakeCtr.controlsLock.value = true;
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyL);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyL);
        expect(fakeCtr.onLockControlCalls, 1);
        expect(fakeCtr.controlsLock.value, isFalse);

        // Re-lock in fullscreen and verify Escape is in allowlist.
        fakeCtr.isFullScreen.value = true;
        fakeCtr.controlsLock.value = true;
        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        expect(fakeCtr.triggerFullScreenCalls, 2);
        expect(fakeCtr.controlsLock.value, isFalse);

        // ArrowUp while muted clears isMuted = false and increases volume.
        expect(fakeCtr.isMuted, isTrue);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
        expect(fakeCtr.isMuted, isFalse);
        expect(fakeCtr.setVolumeCalls, greaterThanOrEqualTo(1));

        // Losing focus while isSeeking == true must call onSeekEnd().
        expect(fakeCtr.isSeeking.value, isTrue);
        externalFocus.requestFocus();
        await tester.pump();
        expect(fakeCtr.onSeekEndCalls, 1);
        expect(fakeCtr.isSeeking.value, isFalse);
      },
    );

    test(
      'live_room/controller.dart accepts targetQn, resets indices in _initStreamIndex, and bounds-clamps initLiveUrl',
      () {
        final src = _readRepoFile('lib/pages/live_room/controller.dart');
        final queryBlock = _extractBlock(
          src,
          'Future<void> queryLiveUrl({',
          'List<Stream> stream = const [];',
        );
        expect(queryBlock, contains('LiveQuality? targetQn,'));
        expect(queryBlock, contains('var qn = targetQn ?? currentQn.value;'));

        final initIdxBlock = _extractBlock(
          src,
          'void _initStreamIndex() {',
          'Future<void>? initLiveUrl({',
        );
        expect(
          initIdxBlock,
          contains('streamIndex = 0;\n    formatIndex = 0;\n    codecIndex = 0;'),
        );

        final initUrlBlock = _extractBlock(
          src,
          'Future<void>? initLiveUrl({',
          'Future<void> queryLiveInfoH5() async {',
        );
        expect(initUrlBlock, contains('if (stream.isEmpty)'));
        expect(initUrlBlock, contains('clampedStreamIndex'));
        expect(initUrlBlock, contains('clampedFormatIndex'));
        expect(initUrlBlock, contains('clampedCodecIndex'));
        expect(initUrlBlock, contains('clampedLiveUrlIndex'));
      },
    );

    test(
      'live_room/view.dart clears fsSC via _fsSub isFullScreen listener (not inside build) and cancels _fsSub in dispose()',
      () {
        final src = _readRepoFile('lib/pages/live_room/view.dart');
        expect(src, contains('StreamSubscription<bool>? _fsSub;'));
        final initBlock = _extractBlock(
          src,
          'void initState() {',
          'void _setPlayCallBack() {',
        );
        expect(
          initBlock,
          contains(
            '_fsSub = plPlayerController.isFullScreen.listen((fs) {\n        if (!fs && !plPlayerController.isDesktopPip) {\n          liveController.fsSC.value = null;\n        }\n      });',
          ),
        );
        final disposeBlock = _extractBlock(
          src,
          '@override\n  void dispose() {',
          '@override\n  void didChangeAppLifecycleState(',
        );
        expect(disposeBlock, contains('_fsSub?.cancel();'));
        expect(disposeBlock, contains('_fsSub = null;'));

        final buildBlock = _extractBlock(
          src,
          'Widget _onBuild() {',
          'Widget _onlineBuilder() {',
        );
        expect(buildBlock, isNot(contains('fsSC.value = null')));
      },
    );

    testWidgets(
      'LivePlayerLayout clamps SC width/height and offset cleanly in tiny viewports without negative constraints',
      (WidgetTester tester) async {
        final src = _readRepoFile(
          'lib/pages/live_room/widgets/live_player_layout.dart',
        );
        final layoutScBlock = _extractBlock(
          src,
          'void _layoutSc(RenderBox sc) {',
          '@override\n  void paint(',
        );
        expect(
          layoutScBlock,
          contains(
            'math.max(\n      0.0,\n      math.min(_scWidth, size.width - _scPadding * 2 - _padding),\n    )',
          ),
        );
        expect(
          layoutScBlock,
          contains('math.max(0.0, size.height - _scPadding * 2)'),
        );

        const scKey = ValueKey<String>('sc');
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 40,
                height: 40,
                child: LivePlayerLayout(
                  scWidth: 300,
                  padding: 100,
                  player: SizedBox.expand(),
                  sc: SizedBox(key: scKey, width: 200, height: 150),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final scSize = tester.getSize(find.byKey(scKey));
        expect(scSize.width, 0.0);
        expect(scSize.height, 0.0);
      },
    );
  });

  group('Wave AW4: Deferred TabController Disposal', () {
    test(
      'live_area/controller.dart and live_area_detail/controller.dart defer TabController disposal post-frame and drain in onClose()',
      () {
        for (final path in const <String>[
          'lib/pages/live_area/controller.dart',
          'lib/pages/live_area_detail/controller.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('final List<TabController> _pendingDisposeTabControllers = [];'),
            reason: path,
          );
          expect(
            src,
            contains('WidgetsBinding.instance.addPostFrameCallback((_) {'),
            reason: path,
          );
          expect(
            src,
            contains('if (_pendingDisposeTabControllers.remove(ctr)) {\n        ctr.dispose();\n      }'),
            reason: path,
          );
          final closeBlock = _extractBlock(src, 'void onClose() {', 'super.onClose();');
          expect(
            closeBlock,
            contains('for (final ctr in _pendingDisposeTabControllers) {\n      ctr.dispose();\n    }'),
            reason: path,
          );
          expect(
            closeBlock,
            contains('_pendingDisposeTabControllers.clear();'),
            reason: path,
          );
        }
      },
    );

    test(
      'emote/controller.dart and live_emote/controller.dart defer TabController disposal post-frame and drain in onClose()',
      () {
        for (final path in const <String>[
          'lib/pages/emote/controller.dart',
          'lib/pages/live_emote/controller.dart',
        ]) {
          final src = _readRepoFile(path);
          expect(
            src,
            contains('final List<TabController> _pendingDisposeTabControllers = [];'),
            reason: path,
          );
          expect(
            src,
            contains('_scheduleDisposeTabController(tabController);'),
            reason: path,
          );
          expect(
            src,
            contains('WidgetsBinding.instance.addPostFrameCallback((_) {'),
            reason: path,
          );
          final closeBlock = _extractBlock(src, 'void onClose() {', 'super.onClose();');
          expect(
            closeBlock,
            contains('for (final ctr in _pendingDisposeTabControllers) {\n      ctr.dispose();\n    }'),
            reason: path,
          );
          expect(
            closeBlock,
            contains('_pendingDisposeTabControllers.clear();'),
            reason: path,
          );
        }
      },
    );

    test(
      'video/controller.dart exposes replaceTabController with deferred disposal & onClose drain; video/view.dart delegates to it',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/video/controller.dart');
        final replaceBlock = _extractBlock(
          ctrlSrc,
          'final List<TabController> _pendingDisposeTabControllers = [];',
          'return tabCtr;\n  }',
        );
        expect(
          replaceBlock,
          contains('TabController replaceTabController(int length, {int? initialIndex})'),
        );
        expect(replaceBlock, contains('_pendingDisposeTabControllers.add(oldCtr);'));
        expect(
          replaceBlock,
          contains('WidgetsBinding.instance.addPostFrameCallback((_) {'),
        );
        expect(
          replaceBlock,
          contains('if (_pendingDisposeTabControllers.remove(oldCtr)) {\n        oldCtr.dispose();\n      }'),
        );
        expect(
          ctrlSrc,
          contains(
            'for (final ctr in _pendingDisposeTabControllers) {\n      ctr.dispose();\n    }\n    _pendingDisposeTabControllers.clear();',
          ),
        );

        final viewSrc = _readRepoFile('lib/pages/video/view.dart');
        expect(
          viewSrc,
          contains('videoDetailController.replaceTabController(tabs.length);'),
        );
      },
    );
  });

  group('Wave AW5: Scaffold/Overlay/Timer Leaks + Bubble & DLNA', () {
    testWidgets(
      'MiniScaffold disposes unmounted owned AnimationController on rapid replace and dispose without ticker leaks',
      (WidgetTester tester) async {
        final src = _readRepoFile(
          'lib/common/widgets/scaffold/mini_scaffold.dart',
        );
        expect(src, contains('VoidCallback? _disposePendingController;'));
        expect(src, contains('_disposePendingOwnedController();'));

        final key = GlobalKey<MiniScaffoldState>();
        await tester.pumpWidget(
          MaterialApp(
            home: MiniScaffold(
              key: key,
              body: const SizedBox.expand(),
            ),
          ),
        );

        // Open two bottom sheets synchronously before pumping a frame so the
        // first owned AnimationController never mounts, then unmount before the
        // second mounts. TickerProviderStateMixin would assert on dispose if
        // either controller leaked!
        key.currentState!.showBottomSheet((_) => const SizedBox(height: 100));
        key.currentState!.showBottomSheet((_) => const SizedBox(height: 120));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'BottomSheet_ disposes _verticalDragGestureRecognizer before super.dispose()',
      (WidgetTester tester) async {
        final src = _readRepoFile(
          'lib/common/widgets/scaffold/bottom_sheet.dart',
        );
        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          'super.dispose();\n  }',
        );
        expect(
          disposeBlock.indexOf('..dispose();'),
          lessThan(disposeBlock.indexOf('super.dispose();')),
        );
        expect(disposeBlock, contains('_verticalDragGestureRecognizer = null;'));

        await tester.pumpWidget(
          MaterialApp(
            home: Align(
              alignment: Alignment.bottomCenter,
              child: BottomSheet_(
                enableDrag: true,
                onClosing: () {},
                builder: (_) => const SizedBox(width: 300, height: 180),
              ),
            ),
          ),
        );

        final topLeft = tester.getTopLeft(find.byType(BottomSheet_));
        final g = await tester.startGesture(topLeft + const Offset(20, 10));
        await g.up();
        await tester.pump();

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ShutdownPanel and ShutdownMixin guard mounted in _startTimer, _updateCountdownText, and setState wrapper',
      (WidgetTester tester) async {
        final src = _readRepoFile('lib/services/shutdown_timer_service.dart');
        final panelBlock = _extractBlock(
          src,
          'class _ShutdownPanelState extends State<ShutdownPanel>',
          'mixin ShutdownMixin',
        );
        expect(panelBlock, contains('if (mounted) {\n          setState(fn);\n        }'));

        final mixinBlock = _extractBlock(
          src,
          'bool _updateCountdownText([_]) {',
          'void _stopTimer() {',
        );
        expect(
          mixinBlock,
          contains('if (!mounted || countdownText.subject.isClosed) {\n      _stopTimer();\n      return false;\n    }'),
        );
        expect(
          mixinBlock,
          contains('void _startTimer() {\n    if (!mounted || countdownText.subject.isClosed) return;'),
        );

        late VoidCallback capturedOnCountdown;
        late StateSetter capturedSetState;
        await tester.pumpWidget(
          MaterialApp(
            home: ShutdownPanel(
              builder: (context, countdown, onCountdown, setState) {
                capturedOnCountdown = onCountdown;
                capturedSetState = setState;
                return countdown;
              },
            ),
          ),
        );

        // Unmount ShutdownPanel, then invoke stale callbacks -> must be no-op.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        expect(() => capturedOnCountdown(), returnsNormally);
        expect(() => capturedSetState(() {}), returnsNormally);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SavePanel.shareDirect removes+disposes OverlayEntry idempotently and _SavePanelState.dispose invokes onDirectShareFinished safety net',
      (WidgetTester tester) async {
        final src = _readRepoFile('lib/pages/save_panel/view.dart');
        final shareBlock = _extractBlock(
          src,
          'static void shareDirect({dynamic upMid, dynamic item}) {',
          'static void toSavePanel(',
        );
        expect(shareBlock, contains('bool removed = false;'));
        expect(
          shareBlock,
          contains('if (entry.mounted) {\n        entry.remove();\n      }\n      entry.dispose();'),
        );

        final disposeBlock = _extractBlock(
          src,
          '@override\n  void dispose() {',
          'String _resolveShareTitle()',
        );
        expect(
          disposeBlock,
          contains('scheduleMicrotask(() => widget.onDirectShareFinished?.call());'),
        );

        var finishedCount = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: SavePanel(
              item: const <ReplyInfo>[],
              directShare: false,
              onDirectShareFinished: () => finishedCount++,
            ),
          ),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(finishedCount, 1);
      },
    );

    test(
      'bubble/{controller,view}.dart safely unpacks Get.arguments, scopes _scopeTag + Get.delete, scales mainAxisExtent, and avoids unchecked !',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/bubble/controller.dart');
        expect(ctrlSrc, contains("tribeId = args is Map ? args['id'] : null;"));
        expect(ctrlSrc, contains("const Error('参数错误')"));
        expect(ctrlSrc, isNot(contains('Get.arguments!')));
        expect(ctrlSrc, isNot(contains('tribeId!')));

        final viewSrc = _readRepoFile('lib/pages/bubble/view.dart');
        expect(
          viewSrc,
          contains("late final String _scopeTag = widget.scopeTag ?? '\${identityHashCode(this)}';"),
        );
        expect(
          viewSrc,
          contains(
            "late final String _tag = _isChild\n      ? _childTag(widget.tabIndex, widget.categoryId)\n      : '\$_scopeTag:root:\${widget.categoryId ?? 'all'}';",
          ),
        );
        expect(
          viewSrc,
          contains(
            'if (Get.isRegistered<BubbleController>(tag: _tag)) {\n      Get.delete<BubbleController>(tag: _tag);\n    }',
          ),
        );
        expect(
          viewSrc,
          contains(
            'mainAxisExtent: math.max(\n        56.0,\n        MediaQuery.textScalerOf(context).scale(56.0),\n      ),',
          ),
        );
      },
    );

    test(
      'dlna/view.dart null-safes _url, resets _lastDeviceKey on search, updates _deviceList in place, and defers prevDevice.pause()',
      () {
        final src = _readRepoFile('lib/pages/dlna/view.dart');
        expect(src, contains("late final _url = Get.parameters['url'] ?? '';"));
        expect(src, contains("if (_url.isEmpty) {"));

        final searchBlock = _extractBlock(
          src,
          'Future<void> _onSearch({bool isInit = false}) async {',
          '@override\n  void dispose() {',
        );
        expect(searchBlock, contains('_lastDevice = null;\n      _lastDeviceKey = null;'));
        expect(
          searchBlock,
          contains('_deviceList\n              ..clear()\n              ..addAll(deviceList);'),
        );

        final tapBlock = _extractBlock(
          src,
          'final prevDevice = _lastDevice;',
          "SmartDialog.showToast('投屏失败，请检查设备连接');",
        );
        expect(
          tapBlock.indexOf('await device\n                    .setUrl(_url,'),
          lessThan(tapBlock.indexOf('prevDevice.pause()')),
        );
        expect(tapBlock, contains('var pausedPrev = false;'));
      },
    );
  });

  group('Wave AW6: Video Panels', () {
    test(
      'header_control.dart clears onShowSettingSheet in dispose() and guards mounted + hasData',
      () {
        final src = _readRepoFile('lib/pages/video/widgets/header_control.dart');
        final disposeBlock = _extractBlock(
          src,
          'void dispose() {',
          'void showSettingSheet() {',
        );
        expect(
          disposeBlock,
          contains(
            'if (videoDetailCtr.onShowSettingSheet == showSettingSheet) {\n      videoDetailCtr.onShowSettingSheet = null;\n    }',
          ),
        );
        expect(src, contains('void showSettingSheet() {\n    if (!mounted) return;'));
        expect(src, contains('PlayUrlModel get videoInfo => videoDetailCtr.data;'));
        expect(src, contains('!videoDetailCtr.hasData'));
      },
    );

    test(
      'download_panel/view.dart guards post-frame jumpToItem and uses scaled item height',
      () {
        final src = _readRepoFile('lib/pages/video/download_panel/view.dart');
        final initBlock = _extractBlock(
          src,
          'WidgetsBinding.instance.addPostFrameCallback((_) {',
          '_listController.jumpToItem(',
        );
        expect(initBlock, contains('!mounted ||'));
        expect(initBlock, contains('!_listController.isAttached ||'));
        expect(initBlock, contains('!widget.scrollController.hasClients ||'));
        expect(initBlock, contains('widget.index >= widget.episodes.length'));

        expect(
          src,
          contains(
            'height: math.max(\n          110.0,\n          MediaQuery.textScalerOf(context).scale(100.0) + 12,\n        ),',
          ),
        );
      },
    );

    test(
      'episode_panel/view.dart guards _isFavPending, post-frame mounted, and safe _posList indexing',
      () {
        final src = _readRepoFile('lib/pages/episode_panel/view.dart');
        expect(src, contains('bool _isFavPending = false;'));
        final favBlock = _extractBlock(
          src,
          'Future<void> _onFavSeason(bool isFav) async {',
          'Widget _buildFavBtn(',
        );
        expect(favBlock, contains('if (_isFavPending || seasonId == null) return;'));
        expect(favBlock, contains('if (!mounted || _ugcController.isClosed) return;'));
        expect(favBlock, contains('finally {\n      _isFavPending = false;\n    }'));

        expect(
          src,
          contains(
            'WidgetsBinding.instance.addPostFrameCallback((_) {\n        if (!mounted) return;\n        _jumpToIndex(index: _lastItemIndex);\n      });',
          ),
        );
        expect(
          src,
          contains(
            'final posIdx = _posList[tabIndex];\n      if (posIdx == null || posIdx >= _scrollController.positions.length) {\n        return;\n      }',
          ),
        );
      },
    );

    test(
      'video/introduction/local/controller.dart guards isClosed in jumpToCurr and !isClosed && !ctr.disposed in listCycle seek',
      () {
        final src = _readRepoFile(
          'lib/pages/video/introduction/local/controller.dart',
        );
        expect(
          src,
          contains('if (!isClosed && !ctr.disposed) ctr.play();'),
        );
        expect(
          src,
          contains('void jumpToCurr([_]) {\n    if (isClosed) return;'),
        );
      },
    );

    test(
      'video/post_panel/view.dart prevents duplicate submissions with _isPosting and snapshots List.of(list)',
      () {
        final src = _readRepoFile('lib/pages/video/post_panel/view.dart');
        expect(src, contains('bool _isPosting = false;'));
        final postBlock = _extractBlock(
          src,
          'Future<void> _onPost() async {',
          'if (mounted) setState(() {});\n    }\n  }',
        );
        expect(postBlock, contains('if (_isPosting) return;'));
        expect(postBlock, contains('segments: List.of(list),'));
        expect(postBlock, contains('finally {\n      _isPosting = false;'));
      },
    );

    test(
      'view_point/view.dart and video/member/{controller,view}.dart scale itemExtent and avoid duplicate page++',
      () {
        final vpSrc = _readRepoFile('lib/pages/video/view_point/view.dart');
        expect(
          vpSrc,
          contains(
            'itemExtent: math.max(\n              112.0,\n              MediaQuery.textScalerOf(context).scale(100.0) + 14,\n            ),',
          ),
        );

        final memberViewSrc = _readRepoFile('lib/pages/video/member/view.dart');
        expect(
          memberViewSrc,
          contains(
            'double _itemExtent(BuildContext context) =>\n      math.max(112.0, MediaQuery.textScalerOf(context).scale(100.0) + 14);',
          ),
        );

        final memberCtrlSrc = _readRepoFile(
          'lib/pages/video/member/controller.dart',
        );
        final refreshBlock = _extractBlock(
          memberCtrlSrc,
          'Future<void> onRefresh() {',
          '@override\n  Future<void> onReload()',
        );
        expect(refreshBlock, contains('await queryData();'));
        expect(refreshBlock, isNot(contains('page++')));
        expect(memberCtrlSrc, contains('if (isClosed || reqMid != mid) return;'));
      },
    );
  });

  group('Wave AW7: Search, LiveSearch, LiveDmBlock, Music & LikeDetail', () {
    test(
      'member_search guards child onRefresh with isLoading, deletes child tags in onClose, and deletes parent controller in view dispose',
      () {
        final childSrc = _readRepoFile(
          'lib/pages/member_search/child/controller.dart',
        );
        expect(
          childSrc,
          contains('if (isLoading) return Future.syncValue(null);'),
        );

        final ctrlSrc = _readRepoFile('lib/pages/member_search/controller.dart');
        expect(ctrlSrc, contains("final mid = Get.parameters['mid'] ?? '';"));
        expect(
          ctrlSrc,
          contains('Get.delete<MemberSearchChildController>(tag: _arcTag);'),
        );
        expect(
          ctrlSrc,
          contains('Get.delete<MemberSearchChildController>(tag: _dynTag);'),
        );

        final viewSrc = _readRepoFile('lib/pages/member_search/view.dart');
        expect(viewSrc, contains('final String _tag = Utils.generateRandomString(8);'));
        expect(
          viewSrc,
          contains('Get.delete<MemberSearchController>(tag: _tag);'),
        );
      },
    );

    test(
      'live_search deletes controllers on close/dispose and rebuilds roomDelegate/userDelegate in didChangeDependencies',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/live_search/controller.dart');
        expect(
          ctrlSrc,
          contains('Get.delete<LiveSearchChildController>(tag: _roomTag);'),
        );
        expect(
          ctrlSrc,
          contains('Get.delete<LiveSearchChildController>(tag: _userTag);'),
        );

        final viewSrc = _readRepoFile('lib/pages/live_search/view.dart');
        expect(viewSrc, contains('final String _tag = Utils.generateRandomString(8);'));
        expect(
          viewSrc,
          contains('Get.delete<LiveSearchController>(tag: _tag);'),
        );

        final childViewSrc = _readRepoFile(
          'lib/pages/live_search/child/view.dart',
        );
        final depsBlock = _extractBlock(
          childViewSrc,
          'void didChangeDependencies() {',
          'Widget _buildBody(',
        );
        expect(depsBlock, contains('final textScaler = MediaQuery.textScalerOf(context);'));
        expect(depsBlock, contains('roomDelegate = SliverGridDelegateWithExtentAndRatio('));
        expect(depsBlock, contains('userDelegate = SliverGridDelegateWithMaxCrossAxisExtent('));
      },
    );

    test(
      'live_dm_block null-safes roomId, guards duplicate add/remove, and deletes controller in dispose()',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/live_dm_block/controller.dart');
        expect(ctrlSrc, contains("final roomId = Get.parameters['roomId'] ?? '';"));
        expect(ctrlSrc, contains('bool _isAdding = false;'));
        expect(ctrlSrc, contains('final Set<Object> _removingItems = <Object>{};'));
        expect(ctrlSrc, contains('if (roomId.isEmpty || _isAdding) return;'));
        expect(ctrlSrc, contains('if (!_removingItems.add(key)) return;'));

        final viewSrc = _readRepoFile('lib/pages/live_dm_block/view.dart');
        expect(viewSrc, contains('final String _tag = Utils.generateRandomString(8);'));
        expect(
          viewSrc,
          contains('Get.delete<LiveDmBlockController>(tag: _tag);'),
        );
      },
    );

    test(
      'music/video/{controller,view}.dart safely checks MusicRecommendArgs and handles null musicDetail',
      () {
        final ctrlSrc = _readRepoFile('lib/pages/music/video/controller.dart');
        expect(ctrlSrc, contains('MusicDetail? musicDetail;'));
        expect(ctrlSrc, contains('if (args is MusicRecommendArgs)'));
        expect(ctrlSrc, contains("const Error('参数错误')"));

        final viewSrc = _readRepoFile('lib/pages/music/video/view.dart');
        expect(
          viewSrc,
          contains('tag: args is MusicRecommendArgs ? args.id : null,'),
        );
        expect(viewSrc, contains('title: info == null'));
      },
    );

    test(
      'msg_feed_top/like_detail/view.dart scopes LikeDetailController with _tag and deletes it in dispose()',
      () {
        final viewSrc = _readRepoFile(
          'lib/pages/msg_feed_top/like_detail/view.dart',
        );
        expect(viewSrc, contains('final String _tag = Utils.generateRandomString(8);'));
        expect(
          viewSrc,
          contains(
            'if (Get.isRegistered<LikeDetailController>(tag: _tag)) {\n      Get.delete<LikeDetailController>(tag: _tag);\n    }',
          ),
        );
      },
    );
  });

  group('Wave AW8: ManagedRichText, Whisper Cleanup & Lifecycle Guards', () {
    test(
      'repost_list/widgets/item.dart and audio/view.dart use ManagedRichText and audio/view.dart cleans up tagged controllers',
      () {
        final repostSrc = _readRepoFile(
          'lib/pages/common/dyn/repost_list/widgets/item.dart',
        );
        expect(
          repostSrc,
          contains("import 'package:PiliPlus/common/widgets/managed_rich_text.dart';"),
        );
        expect(repostSrc, contains('ManagedRichText('));

        final audioSrc = _readRepoFile('lib/pages/audio/view.dart');
        expect(
          audioSrc,
          contains("import 'package:PiliPlus/common/widgets/managed_rich_text.dart';"),
        );
        expect(audioSrc, contains('child: ManagedRichText('));
        expect(audioSrc, contains('Get.delete<OnlineAudioController>(tag: _tag);'));
        expect(audioSrc, contains('Get.delete<OfflineAudioController>(tag: _tag);'));
      },
    );

    test(
      'whisper_detail/view.dart deletes EmotePanelController & WhisperDetailController on dispose and guards image picking',
      () {
        final src = _readRepoFile('lib/pages/whisper_detail/view.dart');
        final disposeBlock = _extractBlock(
          src,
          '@override\n  void dispose() {',
          'super.dispose();\n  }',
        );
        final emoteViewSrc = _readRepoFile('lib/pages/emote/view.dart');
        expect(emoteViewSrc, contains('static int _refCount = 0;'));
        expect(
          emoteViewSrc,
          contains(
            'if (Get.isRegistered<EmotePanelController>()) {\n        Get.delete<EmotePanelController>();\n      }',
          ),
        );
        expect(
          disposeBlock,
          contains(
            'if (Get.isRegistered<WhisperDetailController>(tag: _tag)) {\n      Get.delete<WhisperDetailController>(tag: _tag);\n    }',
          ),
        );
        expect(src, contains('bool _isPickingImage = false;'));
        expect(src, contains('if (_isPickingImage) return;'));
      },
    );

    test(
      'dynamics_detail/view.dart guards mounted in _jumpToComment and null-safes rich text nodes & replyInfo',
      () {
        final src = _readRepoFile('lib/pages/dynamics_detail/view.dart');
        final jumpBlock = _extractBlock(
          src,
          'void _jumpToComment([_]) {',
          'position.jumpTo(position.maxScrollExtent);',
        );
        expect(jumpBlock, contains('if (!mounted) return;'));
        expect(src, contains('static String _stripAtRawText(String origText)'));
        expect(src, contains('controller.oid != 0 &&\n                                          controller.replyType != 0'));
      },
    );

    test(
      'search_panel/article/controller.dart guards isClosed in jump2Article post-frame callback',
      () {
        final src = _readRepoFile(
          'lib/pages/search_panel/article/controller.dart',
        );
        final jumpBlock = _extractBlock(
          src,
          'void jump2Article() {',
          'Rx<ArticleOrderType>',
        );
        expect(
          jumpBlock,
          contains(
            'WidgetsBinding.instance.addPostFrameCallback((_) {\n        if (isClosed) return;\n        ArticlePage.toArticlePage(id: cvid, type: .read);\n      });',
          ),
        );
      },
    );
  });
}
