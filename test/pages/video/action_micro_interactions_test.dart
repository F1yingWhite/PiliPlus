import 'package:PiliPlus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/menu_row.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_widget.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

ThemeData _buildBaseDarkTheme() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.pink,
      brightness: Brightness.dark,
    ),
  );
}

bool _readEnableFeedbackOrDefault() {
  try {
    return enableFeedback;
  } on Error {
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Haptic feedback helpers', () {
    final recordedCalls = <MethodCall>[];
    late bool savedEnableFeedback;

    setUp(() {
      savedEnableFeedback = _readEnableFeedbackOrDefault();
      recordedCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            SystemChannels.platform,
            (MethodCall call) async {
              recordedCalls.add(call);
              return null;
            },
          );
    });

    tearDown(() {
      enableFeedback = savedEnableFeedback;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    test(
      'feedBack, feedBackSelection, and feedBackMedium emit lightImpact, selectionClick, and mediumImpact when enabled',
      () async {
        enableFeedback = true;

        feedBack();
        feedBackSelection();
        feedBackMedium();

        await Future<void>.delayed(Duration.zero);

        expect(recordedCalls, hasLength(3));
        expect(
          recordedCalls.map((MethodCall c) => c.method).toList(),
          const <String>[
            'HapticFeedback.vibrate',
            'HapticFeedback.vibrate',
            'HapticFeedback.vibrate',
          ],
        );
        expect(
          recordedCalls.map((MethodCall c) => c.arguments).toList(),
          const <String>[
            'HapticFeedbackType.lightImpact',
            'HapticFeedbackType.selectionClick',
            'HapticFeedbackType.mediumImpact',
          ],
        );
      },
    );

    test(
      'feedBack, feedBackSelection, and feedBackMedium emit 0 platform calls when enableFeedback is false',
      () async {
        enableFeedback = false;

        feedBack();
        feedBackSelection();
        feedBackMedium();

        await Future<void>.delayed(Duration.zero);

        expect(recordedCalls, isEmpty);
      },
    );
  });

  group('TripleWidget and RenderArc', () {
    testWidgets(
      'mounts with RenderArc.isRepaintBoundary == true and paints cleanly across progress 0.0 -> 0.5 -> 1.0',
      (WidgetTester tester) async {
        final controller = AnimationController(
          vsync: tester,
          duration: const Duration(milliseconds: 600),
        );
        addTearDown(controller.dispose);

        Widget buildTriple({
          double size = 28,
          Color color = Colors.pink,
          double strokeWidth = 2,
        }) {
          return MaterialApp(
            home: Scaffold(
              body: Center(
                child: TripleWidget(
                  size: size,
                  color: color,
                  strokeWidth: strokeWidth,
                  animation: controller,
                  child: const Icon(Icons.thumb_up_outlined, size: 18),
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(buildTriple());
        expect(tester.takeException(), isNull);

        final renderArc = tester.renderObject<RenderArc>(
          find.byType(TripleWidget),
        );
        expect(renderArc.isRepaintBoundary, isTrue);
        expect(renderArc.size, const Size.square(28));
        expect(renderArc.color, Colors.pink);
        expect(renderArc.strokeWidth, 2);

        // Paint cleanly at progress = 0.0, 0.5, and 1.0.
        for (final progress in const <double>[0.0, 0.5, 1.0]) {
          controller.value = progress;
          await tester.pump();
          expect(tester.takeException(), isNull);
        }

        // Update visual properties and verify setters update RenderArc cleanly.
        await tester.pumpWidget(
          buildTriple(size: 36, color: Colors.amber, strokeWidth: 3),
        );
        expect(renderArc.preferredSize, 36);
        expect(renderArc.color, Colors.amber);
        expect(renderArc.strokeWidth, 3);
        expect(renderArc.size, const Size.square(36));
        expect(tester.takeException(), isNull);

        // Unmount cleanly and ensure animation listener is removed without error.
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        controller.value = 0.25;
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('ActionItem', () {
    testWidgets(
      'animates cleanly on selectStatus toggle (false -> true -> false) and text changes via AnimatedSwitcher',
      (WidgetTester tester) async {
        var tapCount = 0;

        Widget buildAction({
          required bool selectStatus,
          String? text,
        }) {
          return MaterialApp(
            theme: _buildBaseDarkTheme(),
            home: Scaffold(
              body: SizedBox(
                height: 64,
                child: Row(
                  children: <Widget>[
                    ActionItem(
                      icon: const Icon(Icons.thumb_up_outlined),
                      selectIcon: const Icon(Icons.thumb_up),
                      selectStatus: selectStatus,
                      text: text,
                      onTap: () => tapCount++,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(buildAction(selectStatus: false, text: '99'));
        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.thumb_up_outlined), findsOneWidget);
        expect(find.text('99'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ActionItem),
            matching: find.byType(AnimatedSwitcher),
          ),
          findsNWidgets(2),
        );

        // Tap fires callback cleanly.
        await tester.tap(find.byType(ActionItem));
        await tester.pump();
        expect(tapCount, 1);

        // Toggle false -> true with updated count.
        await tester.pumpWidget(buildAction(selectStatus: true, text: '100'));
        await tester.pump(const Duration(milliseconds: 110));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.thumb_up), findsOneWidget);
        expect(find.text('100'), findsOneWidget);

        // Update text again while selected.
        await tester.pumpWidget(buildAction(selectStatus: true, text: '1.2万'));
        await tester.pump(const Duration(milliseconds: 110));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(find.text('1.2万'), findsOneWidget);

        // Toggle true -> false and also exercise null text fallback ('-').
        await tester.pumpWidget(buildAction(selectStatus: false, text: '99'));
        await tester.pump(const Duration(milliseconds: 110));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.thumb_up_outlined), findsOneWidget);
        expect(find.text('99'), findsOneWidget);

        await tester.pumpWidget(buildAction(selectStatus: false));
        await tester.pumpAndSettle();
        expect(find.text('-'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('ActionRowLineItem', () {
    late bool savedEnableFeedback;

    setUp(() {
      savedEnableFeedback = _readEnableFeedbackOrDefault();
      enableFeedback = false;
    });

    tearDown(() {
      enableFeedback = savedEnableFeedback;
    });

    testWidgets(
      'renders smoothly in unselected and selected states across Dark and Pure Black OLED themes using AnimatedContainer',
      (WidgetTester tester) async {
        final darkTheme = _buildBaseDarkTheme();
        final oledTheme = ThemeUtils.darkenTheme(darkTheme);
        var taps = 0;

        Widget buildChip({
          required ThemeData theme,
          required bool selectStatus,
        }) {
          return MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Center(
                child: ActionRowLineItem(
                  selectStatus: selectStatus,
                  iconData: Icons.favorite_border,
                  text: ' 关注',
                  onTap: () => taps++,
                ),
              ),
            ),
          );
        }

        for (final theme in <ThemeData>[darkTheme, oledTheme]) {
          // Unselected state (selectStatus: false).
          await tester.pumpWidget(
            buildChip(theme: theme, selectStatus: false),
          );
          expect(tester.takeException(), isNull);

          final animatedContainer = tester.widget<AnimatedContainer>(
            find.descendant(
              of: find.byType(ActionRowLineItem),
              matching: find.byType(AnimatedContainer),
            ),
          );
          expect(animatedContainer.duration, const Duration(milliseconds: 180));
          expect(animatedContainer.curve, Curves.easeOutCubic);

          final unselectedDecoration =
              animatedContainer.decoration! as BoxDecoration;
          expect(
            unselectedDecoration.border,
            Border.all(color: theme.colorScheme.outlineVariant),
          );

          final unselectedMaterial = tester.widget<Material>(
            find
                .descendant(
                  of: find.byType(ActionRowLineItem),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(unselectedMaterial.type, MaterialType.transparency);

          // Transition to selected state (selectStatus: true).
          await tester.pumpWidget(
            buildChip(theme: theme, selectStatus: true),
          );
          await tester.pump(const Duration(milliseconds: 90));
          expect(tester.takeException(), isNull);
          await tester.pumpAndSettle();

          final selectedContainer = tester.widget<AnimatedContainer>(
            find.descendant(
              of: find.byType(ActionRowLineItem),
              matching: find.byType(AnimatedContainer),
            ),
          );
          final selectedDecoration =
              selectedContainer.decoration! as BoxDecoration;
          expect(
            selectedDecoration.border,
            Border.all(color: Colors.transparent),
          );

          final selectedMaterial = tester.widget<Material>(
            find
                .descendant(
                  of: find.byType(ActionRowLineItem),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(selectedMaterial.type, MaterialType.canvas);
          expect(selectedMaterial.color, theme.colorScheme.secondaryContainer);

          // Tap fires onTap cleanly.
          await tester.tap(find.byType(ActionRowLineItem));
          await tester.pump();
          expect(tester.takeException(), isNull);
        }

        expect(taps, 2);
      },
    );
  });
}
