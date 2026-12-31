import 'package:PiliPlus/common/widgets/expandable.dart';
import 'package:PiliPlus/common/widgets/image/opus_image_layout.dart';
import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/refresh_indicator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Center(child: child),
    ),
  );
}

void main() {
  group('OpusImageLayout', () {
    testWidgets(
      'handles zero and negative width/height without NaN or Infinity layout crash',
      (tester) async {
        const childKey = ValueKey<String>('img');
        for (final dims in const <(double, double)>[
          (0, 0),
          (0, 120),
          (120, 0),
          (-50, 100),
          (100, -50),
        ]) {
          await tester.pumpWidget(
            _app(
              SizedBox(
                width: 300,
                child: OpusImageLayout(
                  width: dims.$1,
                  height: dims.$2,
                  child: const SizedBox.expand(key: childKey),
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          final size = tester.getSize(find.byKey(childKey));
          final expectedSide = dims.$1 > 0 && dims.$1 < 300.0 ? dims.$1 : 300.0;
          expect(size.isFinite, isTrue);
          expect(size, Size.square(expectedSide));
        }
      },
    );

    testWidgets(
      'centers narrow images with valid aspect ratio and scales wide images to maxWidth',
      (tester) async {
        const childKey = ValueKey<String>('img');
        var tapped = 0;

        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 400,
              child: OpusImageLayout(
                width: 200,
                height: 100,
                child: GestureDetector(
                  key: childKey,
                  onTap: () => tapped++,
                  child: const ColoredBox(color: Colors.blue),
                ),
              ),
            ),
          ),
        );

        final layoutRect = tester.getRect(find.byType(OpusImageLayout));
        final childRect = tester.getRect(find.byKey(childKey));
        expect(childRect.size, const Size(200, 100));
        expect(childRect.left - layoutRect.left, closeTo(100.0, 0.01));

        await tester.tap(find.byKey(childKey));
        await tester.pump();
        expect(tapped, 1);

        // Update to wider than maxWidth -> scales down proportionally.
        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 400,
              child: OpusImageLayout(
                width: 800,
                height: 400,
                child: GestureDetector(
                  key: childKey,
                  onTap: () => tapped++,
                  child: const ColoredBox(color: Colors.blue),
                ),
              ),
            ),
          ),
        );

        expect(tester.getSize(find.byKey(childKey)), const Size(400, 200));
      },
    );
  });

  group('ExpandablePanel', () {
    testWidgets(
      'wraps invisible child in IgnorePointer so hidden buttons ignore taps, and enables them when expanded',
      (tester) async {
        var collapsedTaps = 0;
        var expandedTaps = 0;
        const collapsedKey = ValueKey<String>('collapsed_btn');
        const expandedKey = ValueKey<String>('expanded_btn');

        Widget buildPanel({required bool expand}) {
          return _app(
            SizedBox(
              width: 300,
              child: ExpandablePanel(
                expand: expand,
                collapsed: SizedBox(
                  height: 60,
                  width: 300,
                  child: GestureDetector(
                    key: collapsedKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => collapsedTaps++,
                    child: const Text('Collapsed'),
                  ),
                ),
                expanded: SizedBox(
                  height: 160,
                  width: 300,
                  child: GestureDetector(
                    key: expandedKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => expandedTaps++,
                    child: const Text('Expanded'),
                  ),
                ),
              ),
            ),
          );
        }

        // Initially collapsed: collapsed is interactive, expanded ignores pointer.
        await tester.pumpWidget(buildPanel(expand: false));

        final expandedIgnoreCollapsed = tester.widget<IgnorePointer>(
          find
              .ancestor(
                of: find.byKey(expandedKey),
                matching: find.byType(IgnorePointer),
              )
              .first,
        );
        expect(expandedIgnoreCollapsed.ignoring, isTrue);

        final collapsedIgnoreCollapsed = tester.widget<IgnorePointer>(
          find
              .ancestor(
                of: find.byKey(collapsedKey),
                matching: find.byType(IgnorePointer),
              )
              .first,
        );
        expect(collapsedIgnoreCollapsed.ignoring, isFalse);

        // Tap inside the collapsed panel hits collapsed button, NOT hidden expanded button.
        await tester.tap(find.byKey(collapsedKey));
        await tester.pump();
        expect(collapsedTaps, 1);
        expect(expandedTaps, 0);

        // Attempting to tap the hidden expanded button directly does not fire it.
        await tester.tap(find.byKey(expandedKey), warnIfMissed: false);
        await tester.pump();
        expect(expandedTaps, 0);

        // Expand and settle animation.
        await tester.pumpWidget(buildPanel(expand: true));
        await tester.pumpAndSettle();

        final expandedIgnoreAfter = tester.widget<IgnorePointer>(
          find
              .ancestor(
                of: find.byKey(expandedKey),
                matching: find.byType(IgnorePointer),
              )
              .first,
        );
        expect(expandedIgnoreAfter.ignoring, isFalse);

        final collapsedIgnoreAfter = tester.widget<IgnorePointer>(
          find
              .ancestor(
                of: find.byKey(collapsedKey),
                matching: find.byType(IgnorePointer),
              )
              .first,
        );
        expect(collapsedIgnoreAfter.ignoring, isTrue);

        await tester.tap(find.byKey(expandedKey));
        await tester.pump();
        expect(expandedTaps, 1);

        // Collapse again and verify collapsed button becomes interactive again.
        await tester.pumpWidget(buildPanel(expand: false));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(collapsedKey));
        await tester.pump();
        expect(collapsedTaps, 2);
      },
    );
  });

  group('RefreshIndicator_', () {
    testWidgets(
      'renders visible when initially isRefreshing=true and animates out smoothly when toggled false',
      (tester) async {
        final isRefreshing = true.obs;

        await tester.pumpWidget(
          _app(RefreshIndicator_(isRefreshing: isRefreshing)),
        );

        final indicatorFinder = find.descendant(
          of: find.byType(RefreshIndicator_),
          matching: find.byType(CircularProgressIndicator),
        );
        final scaleFinder = find.descendant(
          of: find.byType(RefreshIndicator_),
          matching: find.byType(ScaleTransition),
        );

        // Frame 0: visible at full scale (1.0).
        expect(indicatorFinder, findsOneWidget);
        final initialTransition = tester.widget<ScaleTransition>(scaleFinder);
        expect(initialTransition.scale.value, 1.0);

        // Toggle to false: must animate out over 200ms rather than snapping away.
        isRefreshing.value = false;
        await tester.pump(); // start reverse animation
        expect(indicatorFinder, findsOneWidget);

        await tester.pump(const Duration(milliseconds: 100));
        expect(indicatorFinder, findsOneWidget);
        final midTransition = tester.widget<ScaleTransition>(scaleFinder);
        expect(midTransition.scale.value, greaterThan(0.0));
        expect(midTransition.scale.value, lessThan(1.0));

        // Finish reverse animation -> collapses to SizedBox.shrink().
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump();
        expect(indicatorFinder, findsNothing);

        // Toggling back to true restores full visibility immediately.
        isRefreshing.value = true;
        await tester.pump();
        expect(indicatorFinder, findsOneWidget);
        final resumedTransition = tester.widget<ScaleTransition>(scaleFinder);
        expect(resumedTransition.scale.value, 1.0);
      },
    );
  });

  group('ProgressBar', () {
    testWidgets(
      'renders and repaints cleanly with cached Paint objects across progress updates, theme changes, and drags',
      (tester) async {
        int? soughtMs;
        var dragStarted = false;
        var dragEnded = false;

        Widget buildBar({
          required int progress,
          required int buffered,
          required int total,
          double barHeight = 5.0,
          Color baseBarColor = Colors.grey,
          Color progressBarColor = Colors.pink,
          Color bufferedBarColor = Colors.white54,
          Color thumbColor = Colors.pinkAccent,
          Color thumbGlowColor = const Color(0x50FF4081),
        }) {
          return _app(
            SizedBox(
              width: 300,
              child: ProgressBar(
                progress: progress,
                buffered: buffered,
                total: total,
                barHeight: barHeight,
                baseBarColor: baseBarColor,
                progressBarColor: progressBarColor,
                bufferedBarColor: bufferedBarColor,
                thumbColor: thumbColor,
                thumbGlowColor: thumbGlowColor,
                thumbRadius: 8.0,
                thumbGlowRadius: 20.0,
                onDragStart: (_) => dragStarted = true,
                onDragUpdate: (_) {},
                onDragEnd: () => dragEnded = true,
                onSeek: (ms) => soughtMs = ms,
              ),
            ),
          );
        }

        await tester.pumpWidget(
          buildBar(progress: 30, buffered: 60, total: 120),
        );
        expect(tester.takeException(), isNull);

        final renderBar = tester.renderObject<RenderProgressBar>(
          find.byType(ProgressBar),
        );
        expect(renderBar.progress, 30);
        expect(renderBar.buffered, 60);
        expect(renderBar.total, 120);
        expect(renderBar.baseBarColor, Colors.grey);
        expect(renderBar.progressBarColor, Colors.pink);

        // Progress updates reuse cached Paint objects and repaint cleanly.
        for (final step in const <(int, int, int)>[
          (0, 0, 120),
          (60, 90, 120),
          (120, 120, 120),
          (0, 0, 0),
          (50, 80, 100),
        ]) {
          await tester.pumpWidget(
            buildBar(progress: step.$1, buffered: step.$2, total: step.$3),
          );
          expect(tester.takeException(), isNull);
        }

        // Theme / color & barHeight updates propagate to cached Paint setters.
        await tester.pumpWidget(
          buildBar(
            progress: 50,
            buffered: 80,
            total: 100,
            barHeight: 8.0,
            baseBarColor: Colors.black26,
            progressBarColor: Colors.teal,
            bufferedBarColor: Colors.tealAccent,
            thumbColor: Colors.cyan,
            thumbGlowColor: const Color(0x6000BCD4),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(renderBar.barHeight, 8.0);
        expect(renderBar.baseBarColor, Colors.black26);
        expect(renderBar.progressBarColor, Colors.teal);
        expect(renderBar.bufferedBarColor, Colors.tealAccent);
        expect(renderBar.thumbColor, Colors.cyan);
        expect(renderBar.thumbGlowColor, const Color(0x6000BCD4));

        // Dragging exercises thumb glow paint and onSeek callback.
        final rect = tester.getRect(find.byType(ProgressBar));
        final gesture = await tester.startGesture(
          Offset(rect.left + rect.width * 0.25, rect.center.dy),
        );
        await tester.pump();
        await gesture.moveTo(
          Offset(rect.left + rect.width * 0.75, rect.center.dy),
        );
        await tester.pump();
        await gesture.up();
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(dragStarted, isTrue);
        expect(dragEnded, isTrue);
        expect(soughtMs, isNotNull);
        expect(soughtMs!, greaterThan(50000));
      },
    );
  });
}
