import 'dart:async';

import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:flutter/services.dart'
    show
        DeviceOrientation,
        KeyDownEvent,
        LogicalKeyboardKey,
        PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

class _FakePlayer extends Fake implements Player {}

class _FakePlPlayerController extends Fake implements PlPlayerController {
  _FakePlPlayerController({
    this.isLive = false,
    this.videoPlayerController,
  });

  @override
  bool isLive;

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
  final RxBool enableShowDanmaku = true.obs;

  @override
  final RxBool enableShowLiveDanmaku = true.obs;

  @override
  RxBool get enableShowDanmakuAdaptive =>
      isLive ? enableShowLiveDanmaku : enableShowDanmaku;

  @override
  bool isDesktopPip = false;

  @override
  bool get tempPlayerConf => true;

  @override
  Timer? longPressTimer;

  int cancelLongPressTimerCalls = 0;
  int setLongPressStatusCalls = 0;
  int triggerFullScreenCalls = 0;
  int onDoubleTapCenterCalls = 0;
  int onLockControlCalls = 0;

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
}

class _FakeIntroController extends Fake implements CommonIntroController {
  @override
  bool isTripling = false;

  int startTripleCalls = 0;
  int cancelTripleCalls = 0;
  int coinCalls = 0;
  int favCalls = 0;
  int viewLaterCalls = 0;

  @override
  void onStartTriple() {
    startTripleCalls++;
  }

  @override
  void onCancelTriple([bool isTapUp = false]) {
    cancelTripleCalls++;
  }

  @override
  void actionCoinVideo() {
    coinCalls++;
  }

  @override
  Future<void> actionFavVideo({bool isQuick = false}) async {
    favCalls++;
  }

  @override
  Future<void> viewLater() async {
    viewLaterCalls++;
  }

  @override
  bool prevPlay() => true;

  @override
  bool nextPlay() => true;
}

void main() {
  Future<void> sendWithModifier(
    WidgetTester tester, {
    required LogicalKeyboardKey modifier,
    required LogicalKeyboardKey key,
  }) async {
    await tester.sendKeyDownEvent(modifier);
    try {
      await tester.sendKeyEvent(key);
    } finally {
      await tester.sendKeyUpEvent(modifier);
    }
    await tester.pump();
  }

  group('Wave M4 PlayerFocus modifier key guard', () {
    testWidgets(
      'returns KeyEventResult.ignored when Ctrl, Alt, or Meta modifier is held (Ctrl+C, Ctrl+R, Ctrl+F do not trigger player actions)',
      (tester) async {
        final playerCtr = _FakePlPlayerController(
          videoPlayerController: _FakePlayer(),
        );
        final introCtr = _FakeIntroController();
        var danmakuCalls = 0;
        var refreshCalls = 0;
        final bubbledDownKeys = <LogicalKeyboardKey>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Focus(
              onKeyEvent: (_, event) {
                if (event is KeyDownEvent) {
                  bubbledDownKeys.add(event.logicalKey);
                }
                return KeyEventResult.handled;
              },
              child: PlayerFocus(
                plPlayerController: playerCtr,
                introController: introCtr,
                onSendDanmaku: () => danmakuCalls++,
                onRefresh: () => refreshCalls++,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
        await tester.pump();

        // Ctrl+C, Ctrl+R, Ctrl+F must be ignored by PlayerFocus and bubble up.
        await sendWithModifier(
          tester,
          modifier: LogicalKeyboardKey.controlLeft,
          key: LogicalKeyboardKey.keyC,
        );
        await sendWithModifier(
          tester,
          modifier: LogicalKeyboardKey.controlLeft,
          key: LogicalKeyboardKey.keyR,
        );
        await sendWithModifier(
          tester,
          modifier: LogicalKeyboardKey.controlLeft,
          key: LogicalKeyboardKey.keyF,
        );

        // Alt+F and Meta+F must also be ignored and bubble up.
        await sendWithModifier(
          tester,
          modifier: LogicalKeyboardKey.altLeft,
          key: LogicalKeyboardKey.keyF,
        );
        await sendWithModifier(
          tester,
          modifier: LogicalKeyboardKey.metaLeft,
          key: LogicalKeyboardKey.keyF,
        );

        expect(tester.takeException(), isNull);
        expect(playerCtr.triggerFullScreenCalls, 0);
        expect(playerCtr.onDoubleTapCenterCalls, 0);
        expect(introCtr.startTripleCalls, 0);
        expect(introCtr.cancelTripleCalls, 0);
        expect(danmakuCalls, 0);
        expect(refreshCalls, 0);

        // Verify PlayerFocus returned KeyEventResult.ignored so every modified
        // keydown bubbled to the ancestor Focus node.
        expect(
          bubbledDownKeys.where((k) => k == LogicalKeyboardKey.keyC),
          hasLength(1),
        );
        expect(
          bubbledDownKeys.where((k) => k == LogicalKeyboardKey.keyR),
          hasLength(1),
        );
        expect(
          bubbledDownKeys.where((k) => k == LogicalKeyboardKey.keyF),
          hasLength(3),
        );

        // Sanity check: unmodified F IS handled by PlayerFocus and does not bubble.
        bubbledDownKeys.clear();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.pump();
        expect(playerCtr.triggerFullScreenCalls, 1);
        expect(bubbledDownKeys, isEmpty);
      },
    );

    testWidgets(
      'Ctrl+R in live mode is ignored and does not invoke onRefresh',
      (tester) async {
        final playerCtr = _FakePlPlayerController(isLive: true);
        var refreshCalls = 0;
        final bubbledDownKeys = <LogicalKeyboardKey>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Focus(
              onKeyEvent: (_, event) {
                if (event is KeyDownEvent) {
                  bubbledDownKeys.add(event.logicalKey);
                }
                return KeyEventResult.handled;
              },
              child: PlayerFocus(
                plPlayerController: playerCtr,
                onSendDanmaku: () {},
                onRefresh: () => refreshCalls++,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
        await tester.pump();

        await sendWithModifier(
          tester,
          modifier: LogicalKeyboardKey.controlLeft,
          key: LogicalKeyboardKey.keyR,
        );

        expect(refreshCalls, 0);
        expect(bubbledDownKeys, contains(LogicalKeyboardKey.keyR));

        // Unmodified R in live mode invokes onRefresh.
        bubbledDownKeys.clear();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
        await tester.pump();
        expect(refreshCalls, 1);
        expect(bubbledDownKeys, isEmpty);
      },
    );
  });

  group('Wave M4 PlayerFocus EditableText focus guard', () {
    testWidgets(
      'returns KeyEventResult.ignored when a descendant TextField has primary focus',
      (tester) async {
        final playerCtr = _FakePlPlayerController(
          videoPlayerController: _FakePlayer(),
        );
        final introCtr = _FakeIntroController();
        var danmakuCalls = 0;
        var refreshCalls = 0;
        final bubbledDownKeys = <LogicalKeyboardKey>[];
        final textController = TextEditingController();
        addTearDown(textController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Focus(
                onKeyEvent: (_, event) {
                  if (event is KeyDownEvent) {
                    bubbledDownKeys.add(event.logicalKey);
                  }
                  return KeyEventResult.handled;
                },
                child: PlayerFocus(
                  plPlayerController: playerCtr,
                  introController: introCtr,
                  onSendDanmaku: () => danmakuCalls++,
                  onRefresh: () => refreshCalls++,
                  child: Center(
                    child: TextField(controller: textController),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // Give primary focus to the descendant TextField (EditableText).
        await tester.tap(find.byType(TextField));
        await tester.pump();
        final primaryContext = FocusManager.instance.primaryFocus?.context;
        expect(primaryContext, isNotNull);
        expect(
          primaryContext!.widget is EditableText ||
              primaryContext.findAncestorWidgetOfExactType<EditableText>() !=
                  null,
          isTrue,
        );

        // Directly verify PlayerFocus's Focus.onKeyEvent returns ignored for
        // player shortcuts while EditableText owns primary focus.
        final playerFocusWidget = tester.widget<Focus>(
          find
              .descendant(
                of: find.byType(PlayerFocus),
                matching: find.byType(Focus),
              )
              .first,
        );
        final focusNode = FocusManager.instance.primaryFocus!;
        for (final key in const <LogicalKeyboardKey>[
          LogicalKeyboardKey.space,
          LogicalKeyboardKey.keyF,
          LogicalKeyboardKey.keyQ,
          LogicalKeyboardKey.keyW,
          LogicalKeyboardKey.keyE,
          LogicalKeyboardKey.keyR,
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
        ]) {
          final result = playerFocusWidget.onKeyEvent!(
            focusNode,
            KeyDownEvent(
              physicalKey: key.physicalKeyForTest,
              logicalKey: key,
              timeStamp: Duration.zero,
            ),
          );
          expect(
            result,
            KeyEventResult.ignored,
            reason: '$key should be ignored when EditableText has focus',
          );
        }

        // Also dispatch real keyboard events through the focus tree and confirm
        // zero player/intro/danmaku actions are triggered and keys bubble past PlayerFocus.
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(playerCtr.triggerFullScreenCalls, 0);
        expect(playerCtr.onDoubleTapCenterCalls, 0);
        expect(introCtr.startTripleCalls, 0);
        expect(introCtr.coinCalls, 0);
        expect(introCtr.favCalls, 0);
        expect(danmakuCalls, 0);
        expect(refreshCalls, 0);
        expect(
          bubbledDownKeys,
          containsAll(<LogicalKeyboardKey>[
            LogicalKeyboardKey.keyF,
            LogicalKeyboardKey.keyQ,
            LogicalKeyboardKey.keyW,
            LogicalKeyboardKey.keyE,
          ]),
        );
      },
    );
  });

  group('Wave M4 PlayerFocus null introController & null canPlay guards', () {
    testWidgets(
      'handles null introController and null canPlay cleanly on Q, W, E, and Space without null-check crashes',
      (tester) async {
        final playerCtr = _FakePlPlayerController(
          isLive: false,
          videoPlayerController: _FakePlayer(),
        );
        final bubbledDownKeys = <LogicalKeyboardKey>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Focus(
              onKeyEvent: (_, event) {
                if (event is KeyDownEvent) {
                  bubbledDownKeys.add(event.logicalKey);
                }
                return KeyEventResult.handled;
              },
              child: PlayerFocus(
                plPlayerController: playerCtr,
                introController: null,
                canPlay: null,
                onSendDanmaku: () {},
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
        await tester.pump();

        // Q (key down + up), W, E, T, V, G, [, ] must all be handled safely
        // with introController == null.
        for (final key in const <LogicalKeyboardKey>[
          LogicalKeyboardKey.keyQ,
          LogicalKeyboardKey.keyW,
          LogicalKeyboardKey.keyE,
          LogicalKeyboardKey.keyR,
          LogicalKeyboardKey.keyT,
          LogicalKeyboardKey.keyV,
          LogicalKeyboardKey.keyG,
          LogicalKeyboardKey.bracketLeft,
          LogicalKeyboardKey.bracketRight,
        ]) {
          await tester.sendKeyEvent(key);
        }
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(bubbledDownKeys, isEmpty);

        // Space with canPlay == null defaults to true and toggles playback
        // cleanly when a player is attached.
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(playerCtr.onDoubleTapCenterCalls, 1);
        expect(bubbledDownKeys, isEmpty);
      },
    );

    testWidgets(
      'Space respects canPlay returning false and stays safe when videoPlayerController is null',
      (tester) async {
        final playerCtrWithPlayer = _FakePlPlayerController(
          isLive: false,
          videoPlayerController: _FakePlayer(),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: PlayerFocus(
              plPlayerController: playerCtrWithPlayer,
              introController: null,
              canPlay: () => false,
              onSendDanmaku: () {},
              child: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(playerCtrWithPlayer.onDoubleTapCenterCalls, 0);

        // With null videoPlayerController and null canPlay, Space does not crash.
        final playerCtrNoPlayer = _FakePlPlayerController(
          isLive: false,
          videoPlayerController: null,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: PlayerFocus(
              plPlayerController: playerCtrNoPlayer,
              introController: null,
              canPlay: null,
              onSendDanmaku: () {},
              child: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(playerCtrNoPlayer.onDoubleTapCenterCalls, 0);
      },
    );
  });
}

extension on LogicalKeyboardKey {
  PhysicalKeyboardKey get physicalKeyForTest => switch (this) {
    LogicalKeyboardKey.space => PhysicalKeyboardKey.space,
    LogicalKeyboardKey.keyF => PhysicalKeyboardKey.keyF,
    LogicalKeyboardKey.keyQ => PhysicalKeyboardKey.keyQ,
    LogicalKeyboardKey.keyW => PhysicalKeyboardKey.keyW,
    LogicalKeyboardKey.keyE => PhysicalKeyboardKey.keyE,
    LogicalKeyboardKey.keyR => PhysicalKeyboardKey.keyR,
    LogicalKeyboardKey.enter => PhysicalKeyboardKey.enter,
    LogicalKeyboardKey.arrowLeft => PhysicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight => PhysicalKeyboardKey.arrowRight,
    _ => PhysicalKeyboardKey.keyA,
  };
}
