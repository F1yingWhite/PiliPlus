import 'package:PiliPlus/models_new/live/live_superchat/item.dart';
import 'package:PiliPlus/models_new/live/live_superchat/user_info.dart';
import 'package:PiliPlus/pages/live_room/superchat/superchat_card.dart';
import 'package:PiliPlus/pages/live_room/widgets/live_player_layout.dart';
import 'package:PiliPlus/pages/live_room/widgets/live_room_layout.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const bgKey = ValueKey<String>('bg');
  const appBarKey = ValueKey<String>('appBar');
  const playerKey = ValueKey<String>('player');
  const inputKey = ValueKey<String>('input');
  const chatKey = ValueKey<String>('chat');
  const scKey = ValueKey<String>('sc');

  Future<void> pumpLiveRoomLayout(
    WidgetTester tester, {
    required Size viewport,
    required EdgeInsets padding,
    required bool isVertical,
    required bool isPortrait,
    bool isFullScreen = false,
  }) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: viewport.width,
            height: viewport.height,
            child: LiveRoomLayout(
              padding: padding,
              isVertical: isVertical,
              isPortrait: isPortrait,
              isFullScreen: isFullScreen,
              background: const SizedBox.expand(key: bgKey),
              appBar: const SizedBox.expand(key: appBarKey),
              player: const SizedBox.expand(key: playerKey),
              input: const SizedBox.expand(key: inputKey),
              chat: const SizedBox.expand(key: chatKey),
            ),
          ),
        ),
      ),
    );
  }

  void expectFiniteNonNegative(WidgetTester tester, Key key) {
    final size = tester.getSize(find.byKey(key));
    expect(size.isFinite, isTrue, reason: '$key size must be finite');
    expect(
      size.width,
      greaterThanOrEqualTo(0.0),
      reason: '$key width must be >= 0',
    );
    expect(
      size.height,
      greaterThanOrEqualTo(0.0),
      reason: '$key height must be >= 0',
    );
  }

  SuperChatItem makeSuperChatItem({
    int id = 1001,
    int durationSeconds = 30,
    int? startTime,
    int? endTime,
    String message = 'Hello SuperChat!',
  }) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final start = startTime ?? now;
    return SuperChatItem(
      id: id,
      uid: 42,
      price: 50,
      backgroundColor: '#EDF5FF',
      backgroundBottomColor: '#2A60B2',
      backgroundPriceColor: '#7497CD',
      messageFontColor: '#FFFFFF',
      startSime: start,
      endTime: endTime ?? (start + durationSeconds),
      message: message,
      token: 'tok',
      ts: start,
      userInfo: UserInfo(
        face: '',
        faceFrame: null,
        uname: 'LiveFan',
        nameColor: '#666666',
      ),
      roomid: 12345,
    );
  }

  group('Wave M3 LiveRoomLayout extreme viewports & oversized padding', () {
    const oversizedPadding = EdgeInsets.fromLTRB(200, 150, 200, 150);

    testWidgets(
      '.PP mode handles narrow viewports (120x80, zero) with oversized padding cleanly',
      (tester) async {
        for (final isFullScreen in const <bool>[false, true]) {
          for (final viewport in const <Size>[Size(120, 80), Size.zero]) {
            await pumpLiveRoomLayout(
              tester,
              viewport: viewport,
              padding: oversizedPadding,
              isVertical: true,
              isPortrait: true,
              isFullScreen: isFullScreen,
            );

            expect(tester.takeException(), isNull);
            expectFiniteNonNegative(tester, appBarKey);
            expectFiniteNonNegative(tester, playerKey);
            if (!isFullScreen) {
              expectFiniteNonNegative(tester, bgKey);
              expectFiniteNonNegative(tester, inputKey);
              expectFiniteNonNegative(tester, chatKey);
            }
          }
        }
      },
    );

    testWidgets(
      '.PH mode handles narrow viewports (120x80, zero) with oversized padding cleanly',
      (tester) async {
        for (final isFullScreen in const <bool>[false, true]) {
          for (final viewport in const <Size>[Size(120, 80), Size.zero]) {
            await pumpLiveRoomLayout(
              tester,
              viewport: viewport,
              padding: oversizedPadding,
              isVertical: false,
              isPortrait: true,
              isFullScreen: isFullScreen,
            );

            expect(tester.takeException(), isNull);
            expectFiniteNonNegative(tester, appBarKey);
            expectFiniteNonNegative(tester, playerKey);
            if (!isFullScreen) {
              expectFiniteNonNegative(tester, bgKey);
              expectFiniteNonNegative(tester, inputKey);
              expectFiniteNonNegative(tester, chatKey);
            }
          }
        }
      },
    );

    testWidgets(
      '.H mode handles short landscape viewports and extreme padding without negative sizes',
      (tester) async {
        // SizeExt.isPortrait is false when width >= 600 && height < width.
        // Test short landscape viewports with oversized & extreme padding so
        // horizontal/vertical subtractions would go negative without clamping.
        const paddings = <EdgeInsets>[
          oversizedPadding,
          EdgeInsets.fromLTRB(500, 200, 500, 200),
        ];
        const viewports = <Size>[Size(640, 80), Size(700, 100)];

        for (final isFullScreen in const <bool>[false, true]) {
          for (final padding in paddings) {
            for (final viewport in viewports) {
              await pumpLiveRoomLayout(
                tester,
                viewport: viewport,
                padding: padding,
                isVertical: false,
                isPortrait: false,
                isFullScreen: isFullScreen,
              );

              expect(tester.takeException(), isNull);
              expectFiniteNonNegative(tester, appBarKey);
              expectFiniteNonNegative(tester, playerKey);
              if (!isFullScreen) {
                expectFiniteNonNegative(tester, bgKey);
                expectFiniteNonNegative(tester, inputKey);
                expectFiniteNonNegative(tester, chatKey);
              }
            }
          }
        }
      },
    );

    testWidgets(
      'updates cleanly across .PP, .PH, and .H modes on standard viewports',
      (tester) async {
        await pumpLiveRoomLayout(
          tester,
          viewport: const Size(400, 800),
          padding: const EdgeInsets.fromLTRB(0, 24, 0, 16),
          isVertical: true,
          isPortrait: true,
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byKey(playerKey)).width, 400.0);
        expect(tester.getSize(find.byKey(playerKey)).height, greaterThan(0.0));

        await pumpLiveRoomLayout(
          tester,
          viewport: const Size(400, 800),
          padding: const EdgeInsets.fromLTRB(0, 24, 0, 16),
          isVertical: false,
          isPortrait: true,
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byKey(playerKey)).width, 400.0);
        expect(tester.getSize(find.byKey(chatKey)).height, greaterThan(0.0));

        await pumpLiveRoomLayout(
          tester,
          viewport: const Size(1200, 700),
          padding: const EdgeInsets.fromLTRB(32, 24, 24, 16),
          isVertical: false,
          isPortrait: false,
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byKey(playerKey)).width, greaterThan(0.0));
        expect(tester.getSize(find.byKey(chatKey)).width, greaterThan(0.0));
      },
    );
  });

  group('Wave M3 LivePlayerLayout updateRenderObject', () {
    Future<void> pumpLivePlayerLayout(
      WidgetTester tester, {
      required double scWidth,
      required double padding,
      bool includeSc = true,
    }) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 800,
              height: 450,
              child: LivePlayerLayout(
                scWidth: scWidth,
                padding: padding,
                sc: includeSc ? const SizedBox(key: scKey, height: 80) : null,
                player: const SizedBox.expand(key: playerKey),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'updates scWidth and padding via updateRenderObject without layout-phase assertion failures',
      (tester) async {
        await pumpLivePlayerLayout(tester, scWidth: 220, padding: 12);
        expect(tester.takeException(), isNull);

        expect(
          tester.getRect(find.byKey(playerKey)),
          const Rect.fromLTWH(0, 0, 800, 450),
        );
        // _scPadding = 25.0 -> left = 25 + 12 = 37, top = 450 - 80 - 25 = 345.
        expect(
          tester.getRect(find.byKey(scKey)),
          const Rect.fromLTWH(37, 345, 220, 80),
        );

        // Re-pump with updated scWidth & padding: setters must schedule
        // markNeedsLayout() rather than mutating layout during updateRenderObject.
        await pumpLivePlayerLayout(tester, scWidth: 310, padding: 40);
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.byKey(scKey)),
          const Rect.fromLTWH(65, 345, 310, 80),
        );

        // Re-pump with only padding changed, then only scWidth changed.
        await pumpLivePlayerLayout(tester, scWidth: 310, padding: 0);
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.byKey(scKey)),
          const Rect.fromLTWH(25, 345, 310, 80),
        );

        await pumpLivePlayerLayout(tester, scWidth: 180, padding: 0);
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.byKey(scKey)),
          const Rect.fromLTWH(25, 345, 180, 80),
        );
      },
    );

    testWidgets(
      'handles toggling sc slot between null and non-null across updates cleanly',
      (tester) async {
        await pumpLivePlayerLayout(
          tester,
          scWidth: 200,
          padding: 16,
          includeSc: false,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(scKey), findsNothing);

        await pumpLivePlayerLayout(
          tester,
          scWidth: 260,
          padding: 20,
          includeSc: true,
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.byKey(scKey)),
          const Rect.fromLTWH(45, 345, 260, 80),
        );

        await pumpLivePlayerLayout(
          tester,
          scWidth: 280,
          padding: 10,
          includeSc: false,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(scKey), findsNothing);
      },
    );
  });

  group('Wave M3 SuperChatCard countdown, persistentSC, and disposal', () {
    Widget wrapCard(Widget child) {
      return MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 360, child: child),
        ),
      );
    }

    testWidgets(
      'mounts countdown inside RepaintBoundary and ticks down cleanly',
      (tester) async {
        final item = makeSuperChatItem(durationSeconds: 20);
        var removeCount = 0;

        await tester.pumpWidget(
          wrapCard(
            SuperChatCard(
              item: item,
              onRemove: () => removeCount++,
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('LiveFan'), findsOneWidget);
        expect(find.text('￥50'), findsOneWidget);
        expect(find.text('Hello SuperChat!'), findsOneWidget);

        final countdownFinder = find.descendant(
          of: find.byType(SuperChatCard),
          matching: find.byType(ValueListenableBuilder<int>),
        );
        expect(countdownFinder, findsOneWidget);

        // Countdown builder must be isolated inside a RepaintBoundary within SuperChatCard.
        final countdownBoundary = find.descendant(
          of: find.byType(SuperChatCard),
          matching: find.ancestor(
            of: countdownFinder,
            matching: find.byType(RepaintBoundary),
          ),
        );
        expect(countdownBoundary, findsOneWidget);

        final initialText = tester
            .widget<Text>(
              find.descendant(of: countdownFinder, matching: find.byType(Text)),
            )
            .data!;
        final initialRemaining = int.parse(initialText);
        expect(initialRemaining, greaterThan(0));

        await tester.pump(const Duration(seconds: 1));
        final nextText = tester
            .widget<Text>(
              find.descendant(of: countdownFinder, matching: find.byType(Text)),
            )
            .data!;
        expect(int.parse(nextText), initialRemaining - 1);
        expect(removeCount, 0);

        // Unmount before test end to verify clean timer & RxInt disposal.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
        expect(tester.takeException(), isNull);
        expect(removeCount, 0);
      },
    );

    testWidgets(
      'handles persistentSC updates cleanly in both directions without leaking timers or RxInt',
      (tester) async {
        final item = makeSuperChatItem(durationSeconds: 30);
        var removeCount = 0;

        // Start in non-persistent countdown mode.
        await tester.pumpWidget(
          wrapCard(
            SuperChatCard(
              item: item,
              persistentSC: false,
              onRemove: () => removeCount++,
            ),
          ),
        );
        expect(
          find.descendant(
            of: find.byType(SuperChatCard),
            matching: find.byType(ValueListenableBuilder<int>),
          ),
          findsOneWidget,
        );

        // Switch to persistentSC: true -> disposes _remains, cancels timer, shows timestamp.
        await tester.pumpWidget(
          wrapCard(
            SuperChatCard(
              item: item,
              persistentSC: true,
              onRemove: () => removeCount++,
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: find.byType(SuperChatCard),
            matching: find.byType(ValueListenableBuilder<int>),
          ),
          findsNothing,
        );
        final formattedStart = DateFormatUtils.format(
          item.startSime,
          format: DateFormatUtils.longFormatDs,
        );
        expect(find.text(formattedStart), findsOneWidget);

        // Advance well past original duration: timer must have been cancelled.
        await tester.pump(const Duration(seconds: 40));
        expect(removeCount, 0);
        expect(tester.takeException(), isNull);

        // Switch back to persistentSC: false -> recreates _remains & timer cleanly.
        await tester.pumpWidget(
          wrapCard(
            SuperChatCard(
              item: item,
              persistentSC: false,
              onRemove: () => removeCount++,
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final countdownFinder = find.descendant(
          of: find.byType(SuperChatCard),
          matching: find.byType(ValueListenableBuilder<int>),
        );
        expect(countdownFinder, findsOneWidget);

        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);

        // Dispose cleanly.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'invokes onRemove and marks expired when countdown finishes, and disposes cleanly when unmounted mid-countdown',
      (tester) async {
        final item = makeSuperChatItem(durationSeconds: 3);
        var removeCount = 0;

        await tester.pumpWidget(
          wrapCard(
            SuperChatCard(
              item: item,
              onRemove: () => removeCount++,
            ),
          ),
        );

        final countdownFinder = find.descendant(
          of: find.byType(SuperChatCard),
          matching: find.byType(ValueListenableBuilder<int>),
        );
        final initialRemaining = int.parse(
          tester
              .widget<Text>(
                find.descendant(of: countdownFinder, matching: find.byType(Text)),
              )
              .data!,
        );

        // Tick down to 0, then one more tick triggers _onRemove().
        for (var i = 0; i <= initialRemaining; i++) {
          await tester.pump(const Duration(seconds: 1));
        }

        expect(removeCount, 1);
        expect(item.expired, isTrue);
        expect(tester.takeException(), isNull);

        // Unmount an active card mid-countdown and confirm no callbacks fire
        // and no pending timers remain.
        final activeItem = makeSuperChatItem(id: 2002, durationSeconds: 25);
        var activeRemoveCount = 0;
        await tester.pumpWidget(
          wrapCard(
            SuperChatCard(
              item: activeItem,
              onRemove: () => activeRemoveCount++,
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 30));

        expect(activeRemoveCount, 0);
        expect(activeItem.expired, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
