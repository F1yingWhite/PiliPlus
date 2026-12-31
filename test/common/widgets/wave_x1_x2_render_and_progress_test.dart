import 'dart:ui' show PointerDeviceKind, SemanticsAction;

import 'package:PiliPlus/common/widgets/custom_offset.dart';
import 'package:PiliPlus/common/widgets/dynamic_sliver_app_bar/dynamic_sliver_app_bar.dart';
import 'package:PiliPlus/common/widgets/marquee.dart';
import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart'
    hide RenderProgressBar;
import 'package:PiliPlus/common/widgets/sliver_wrap.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Center(child: child),
    ),
  );
}

ProgressBar _buildProgressBar({
  int progress = 0,
  int total = 200,
  int buffered = 0,
  double barHeight = 5.0,
  double thumbRadius = 10.0,
  OnSeek? onSeek,
  ThumbDragStartCallback? onDragStart,
  ThumbDragUpdateCallback? onDragUpdate,
  VoidCallback? onDragEnd,
  PointerEventListener? onHover,
  VoidCallback? onExit,
}) {
  return ProgressBar(
    progress: progress,
    total: total,
    buffered: buffered,
    barHeight: barHeight,
    thumbRadius: thumbRadius,
    baseBarColor: Colors.grey,
    progressBarColor: Colors.pink,
    bufferedBarColor: Colors.white54,
    thumbColor: Colors.pinkAccent,
    thumbGlowColor: const Color(0x50FF4081),
    onSeek: onSeek,
    onDragStart: onDragStart,
    onDragUpdate: onDragUpdate,
    onDragEnd: onDragEnd,
    onHover: onHover,
    onExit: onExit,
  );
}

void main() {
  group('ProgressBar (AudioVideoProgressBar)', () {
    testWidgets(
      'zero and tiny width lay out and handle drag/tap/hover without division-by-zero or ArgumentError',
      (tester) async {
        final hoverCalls = <(double, int)>[];
        final dragStarts = <ThumbDragDetails>[];
        final seekCalls = <int>[];

        for (final size in const <Size>[Size(2, 10), Size(0, 10)]) {
          await tester.pumpWidget(
            _app(
              SizedBox(
                width: size.width,
                height: size.height,
                child: _buildProgressBar(
                  progress: 50,
                  total: 200,
                  buffered: 100,
                  barHeight: 5.0,
                  onDragStart: dragStarts.add,
                  onDragUpdate: (_) {},
                  onDragEnd: () {},
                  onSeek: seekCalls.add,
                  onHover: (dx, seconds) => hoverCalls.add((dx, seconds)),
                  onExit: () {},
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);

          final barFinder = find.byType(ProgressBar);
          final rect = tester.getRect(barFinder);
          expect(rect.width, size.width);

          // Drag across the tiny/zero-width bar.
          final drag = await tester.startGesture(rect.center);
          await tester.pump();
          await drag.moveBy(const Offset(10, 0));
          await tester.pump();
          await drag.up();
          await tester.pump();
          expect(tester.takeException(), isNull);

          // Tap the tiny/zero-width bar.
          await tester.tap(barFinder, warnIfMissed: false);
          await tester.pump();
          expect(tester.takeException(), isNull);

          // Hover over the tiny/zero-width bar.
          final mouse = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
          );
          await mouse.addPointer(location: Offset.zero);
          await tester.pump();
          await mouse.moveTo(rect.center);
          await tester.pump();
          await mouse.moveTo(Offset.zero);
          await tester.pump();
          await mouse.removePointer();
          await tester.pump();
          expect(tester.takeException(), isNull);
        }

        // Hover at zero/tiny width must never produce NaN or negative seconds.
        for (final (_, seconds) in hoverCalls) {
          expect(seconds, inInclusiveRange(0, 200));
        }
      },
    );

    testWidgets(
      'semantic increaseAction and decreaseAction invoke onSeek in milliseconds',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          final soughtMs = <int>[];
          await tester.pumpWidget(
            _app(
              SizedBox(
                width: 300,
                height: 30,
                child: _buildProgressBar(
                  progress: 0,
                  total: 200,
                  onSeek: soughtMs.add,
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);

          final barFinder = find.byType(ProgressBar);
          final semanticsNode = tester.getSemantics(barFinder);
          final semanticsOwner = tester
              .renderObject(barFinder)
              .owner!
              .semanticsOwner!;
          void performAction(SemanticsAction action) {
            semanticsOwner.performAction(semanticsNode.id, action);
          }

          // 5% of 200s = 10s -> must be 10000 ms (NOT 10!).
          performAction(SemanticsAction.increase);
          await tester.pump();
          expect(soughtMs, <int>[10000]);

          // Another +5% -> 20s -> 20000 ms.
          performAction(SemanticsAction.increase);
          await tester.pump();
          expect(soughtMs, <int>[10000, 20000]);

          // -5% -> 10s -> 10000 ms.
          performAction(SemanticsAction.decrease);
          await tester.pump();
          expect(soughtMs, <int>[10000, 20000, 10000]);

          // -5% -> 0s -> 0 ms, and further decrease stays clamped at 0 ms.
          performAction(SemanticsAction.decrease);
          await tester.pump();
          performAction(SemanticsAction.decrease);
          await tester.pump();
          expect(soughtMs, <int>[10000, 20000, 10000, 0, 0]);
          expect(tester.takeException(), isNull);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'updating onHover, onExit, and onDragStart between null and non-null works cleanly',
      (tester) async {
        final hoverLog = <int>[];
        var exitCount = 0;
        var dragStartCount = 0;

        Widget build({
          required bool enableHover,
          required bool enableDrag,
        }) {
          return _app(
            SizedBox(
              width: 200,
              height: 30,
              child: _buildProgressBar(
                progress: 20,
                total: 100,
                onDragStart: enableDrag ? (_) => dragStartCount++ : null,
                onHover: enableHover ? (_, sec) => hoverLog.add(sec) : null,
                onExit: enableHover ? () => exitCount++ : null,
              ),
            ),
          );
        }

        // Start with all callbacks null.
        await tester.pumpWidget(build(enableHover: false, enableDrag: false));
        final renderBar = tester.renderObject<RenderProgressBar>(
          find.byType(ProgressBar),
        );
        expect(renderBar.hitTestSelf(Offset.zero), isFalse);
        expect(renderBar.onEnter, isNull);
        expect(renderBar.onExit, isNull);

        // Enable hover and drag callbacks.
        await tester.pumpWidget(build(enableHover: true, enableDrag: true));
        expect(renderBar.hitTestSelf(Offset.zero), isTrue);
        expect(renderBar.onEnter, isNotNull);
        expect(renderBar.onExit, isNotNull);

        final rect = tester.getRect(find.byType(ProgressBar));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await tester.pump();
        await mouse.moveTo(Offset(rect.left + rect.width * 0.5, rect.center.dy));
        await tester.pump();
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(hoverLog, isNotEmpty);
        expect(hoverLog.last, closeTo(50, 2));
        expect(exitCount, 1);

        // Start dragging, then toggle onDragStart to null mid-drag.
        final drag = await tester.startGesture(rect.center);
        await tester.pump();
        await drag.moveBy(const Offset(20, 0));
        await tester.pump();
        expect(dragStartCount, 1);

        await tester.pumpWidget(build(enableHover: false, enableDrag: false));
        await tester.pump();
        expect(renderBar.hitTestSelf(Offset.zero), isFalse);
        expect(renderBar.onEnter, isNull);
        expect(renderBar.onExit, isNull);

        await drag.moveBy(const Offset(20, 0));
        await drag.up();
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Hovering while disabled does not invoke old callbacks.
        final hoverCountBefore = hoverLog.length;
        await mouse.moveTo(rect.center);
        await tester.pump();
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(hoverLog.length, hoverCountBefore);
        expect(exitCount, 1);

        // Re-enable and unmount cleanly.
        await tester.pumpWidget(build(enableHover: true, enableDrag: true));
        await tester.pump();
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('SegmentProgressBar & ViewPointSegmentProgressBar', () {
    testWidgets(
      'SegmentProgressBar mounts with segments and resizes width cleanly including zero width',
      (tester) async {
        const segments = <Segment>[
          Segment(start: 0.0, end: 0.25, color: Colors.green),
          Segment(start: 0.5, end: 0.5, color: Colors.amber),
          Segment(start: 0.75, end: 1.0, color: Colors.red),
        ];

        for (final width in const <double>[300, 120, 0, 400]) {
          await tester.pumpWidget(
            _app(
              SizedBox(
                width: width,
                child: const SegmentProgressBar(
                  height: 4.0,
                  segments: segments,
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byType(SegmentProgressBar)).width, width);
        }
      },
    );

    testWidgets(
      'ViewPointSegmentProgressBar handles resizes, tapping past last segment, and width == 0 without RangeError',
      (tester) async {
        final sought = <Duration>[];
        const segments = <ViewPointSegment>[
          ViewPointSegment(end: 0.3, title: 'Intro', from: 0, to: 30),
          ViewPointSegment(
            end: 0.7,
            title: 'Very Long Chapter Title That Overflows Narrow Width',
            from: 30,
            to: 70,
          ),
        ];

        Widget buildBar({
          required double width,
          required List<ViewPointSegment> items,
          ValueSetter<Duration>? onSeek,
        }) {
          return _app(
            SizedBox(
              width: width,
              child: ViewPointSegmentProgressBar(
                height: 4.0,
                segments: items,
                onSeek: onSeek,
              ),
            ),
          );
        }

        await tester.pumpWidget(
          buildBar(width: 300, items: segments, onSeek: sought.add),
        );
        expect(tester.takeException(), isNull);

        final finder = find.byType(ViewPointSegmentProgressBar);
        final rect = tester.getRect(finder);

        // Tap inside first segment -> seeks to 0s.
        await tester.tapAt(Offset(rect.left + rect.width * 0.1, rect.center.dy));
        await tester.pump();
        expect(sought, <Duration>[Duration.zero]);

        // Tap inside second segment -> seeks to 30s.
        await tester.tapAt(Offset(rect.left + rect.width * 0.5, rect.center.dy));
        await tester.pump();
        expect(sought, <Duration>[Duration.zero, const Duration(seconds: 30)]);

        // Tap past the last segment (0.9 > 0.7) -> must NOT throw RangeError or seek.
        await tester.tapAt(Offset(rect.left + rect.width * 0.9, rect.center.dy));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(sought, hasLength(2));

        // Resize width down and back up.
        for (final width in const <double>[80, 420, 0]) {
          await tester.pumpWidget(
            buildBar(width: width, items: segments, onSeek: sought.add),
          );
          expect(tester.takeException(), isNull);
        }

        // Tap with width == 0 must stay crash-free without calling onSeek.
        await tester.tap(finder, warnIfMissed: false);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(sought, hasLength(2));

        // Empty segments and toggling onSeek to null must also remain crash-free.
        await tester.pumpWidget(
          buildBar(width: 200, items: const [], onSeek: sought.add),
        );
        await tester.tap(finder);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(sought, hasLength(2));

        await tester.pumpWidget(
          buildBar(width: 200, items: segments, onSeek: null),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('DynamicFlexibleSpaceBar', () {
    testWidgets(
      'builds cleanly with opacity == 1.0 and zero NaN/AssertionError when maxExtent == minExtent or infinite',
      (tester) async {
        // Note: FlexibleSpaceBarSettings asserts `minExtent <= maxExtent` in
        // debug mode, while DynamicFlexibleSpaceBar guards `maxExtent <= minExtent`
        // for both zero-delta (equal extents) and release-mode inverted extents.
        for (final config in const <(double, double, double)>[
          (56, 56, 56),
          (0, 0, 0),
          (56, double.infinity, 56),
        ]) {
          await tester.pumpWidget(
            _app(
              FlexibleSpaceBarSettings(
                toolbarOpacity: 1.0,
                minExtent: config.$1,
                maxExtent: config.$2,
                currentExtent: config.$3,
                child: const DynamicFlexibleSpaceBar(
                  background: SizedBox(width: 200, height: 56),
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);

          final opacityWidget = tester.widget<FlexibleSpaceHeaderOpacity>(
            find.byType(FlexibleSpaceHeaderOpacity),
          );
          expect(opacityWidget.opacity.isNaN, isFalse);
          expect(opacityWidget.opacity, 1.0);

          final offsetWidget = tester.widget<CustomOffset>(
            find.byType(CustomOffset),
          );
          expect(offsetWidget.offset, Offset.zero);
        }

        // Also verify DynamicSliverAppBar inside CustomScrollView when child
        // height equals toolbarHeight (deltaExtent == 0).
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: <Widget>[
                  DynamicSliverAppBar(
                    primary: false,
                    toolbarHeight: 56,
                    maxExtent: 56,
                    flexibleSpace: SizedBox(height: 56),
                  ),
                  SliverToBoxAdapter(child: SizedBox(height: 600)),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final sliverOpacity = tester.widget<FlexibleSpaceHeaderOpacity>(
          find.byType(FlexibleSpaceHeaderOpacity),
        );
        expect(sliverOpacity.opacity.isNaN, isFalse);
        expect(sliverOpacity.opacity, 1.0);

        // Normal expandable case: expanded -> opacity 1.0, collapsed -> opacity 0.0.
        await tester.pumpWidget(
          _app(
            const FlexibleSpaceBarSettings(
              toolbarOpacity: 1.0,
              minExtent: 56,
              maxExtent: 200,
              currentExtent: 200,
              child: DynamicFlexibleSpaceBar(
                background: SizedBox(width: 200, height: 200),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          tester
              .widget<FlexibleSpaceHeaderOpacity>(
                find.byType(FlexibleSpaceHeaderOpacity),
              )
              .opacity,
          1.0,
        );

        await tester.pumpWidget(
          _app(
            const FlexibleSpaceBarSettings(
              toolbarOpacity: 1.0,
              minExtent: 56,
              maxExtent: 200,
              currentExtent: 56,
              child: DynamicFlexibleSpaceBar(
                background: SizedBox(width: 200, height: 200),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final collapsedOpacity = tester.widget<FlexibleSpaceHeaderOpacity>(
          find.byType(FlexibleSpaceHeaderOpacity),
        );
        expect(collapsedOpacity.opacity, 0.0);
      },
    );
  });

  group('SliverFixedWrap', () {
    testWidgets(
      'renders oversized children wider than crossAxisExtent without stalling or infinite loop',
      (tester) async {
        final children = <Widget>[
          const SizedBox(width: 500, child: Text('oversized-0')),
          const SizedBox(width: 60, child: Text('normal-1')),
          const SizedBox(width: 60, child: Text('normal-2')),
          const SizedBox(width: 1000, child: Text('oversized-3')),
          const SizedBox(width: 80, child: Text('normal-4')),
        ];

        for (final dims in const <(double, double)>[
          (200.0, 12.0),
          (100.3, 7.7),
        ]) {
          await tester.pumpWidget(
            _app(
              SizedBox(
                width: dims.$1,
                height: 300,
                child: CustomScrollView(
                  slivers: <Widget>[
                    SliverFixedWrap(
                      mainAxisExtent: 40,
                      spacing: dims.$2,
                      runSpacing: 8,
                      delegate: SliverChildListDelegate(children),
                    ),
                  ],
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.text('oversized-0'), findsOneWidget);
          expect(find.text('normal-1'), findsOneWidget);
          expect(find.text('oversized-3'), findsOneWidget);

          // Oversized child must sit at crossAxisOffset 0 and fit within viewport width.
          final oversizedRect = tester.getRect(find.text('oversized-0'));
          final viewRect = tester.getRect(find.byType(CustomScrollView));
          expect(oversizedRect.left, closeTo(viewRect.left, 0.01));
          expect(oversizedRect.width, lessThanOrEqualTo(dims.$1 + 0.01));
        }
      },
    );
  });

  group('Marquee', () {
    testWidgets(
      'updating negative fractional spacing across viewport resizes lays out and paints cleanly without RenderBox-not-laid-out error',
      (tester) async {
        Widget buildMarquee({
          required double viewportWidth,
          required double spacing,
          required bool bounce,
        }) {
          const child = SizedBox(
            width: 320,
            height: 24,
            child: ColoredBox(color: Colors.blue),
          );
          return _app(
            SizedBox(
              width: viewportWidth,
              height: 24,
              child: bounce
                  ? BounceMarquee(
                      velocity: 30,
                      spacing: spacing,
                      child: child,
                    )
                  : NormalMarquee(
                      velocity: 30,
                      spacing: spacing,
                      child: child,
                    ),
            ),
          );
        }

        for (final bounce in const <bool>[false, true]) {
          await tester.pumpWidget(
            buildMarquee(viewportWidth: 120, spacing: -0.25, bounce: bounce),
          );
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);

          // Resize viewport while using negative fractional spacing.
          for (final step in const <(double, double)>[
            (200, -0.25),
            (80, -0.5),
            (160, 24.0),
            (100, -0.3),
            (400, -0.2), // child fits without scrolling -> cancels ticker
            (110, -0.4), // overflows again -> restarts ticker
          ]) {
            await tester.pumpWidget(
              buildMarquee(
                viewportWidth: step.$1,
                spacing: step.$2,
                bounce: bounce,
              ),
            );
            await tester.pump(const Duration(milliseconds: 120));
            expect(tester.takeException(), isNull);
          }

          // Unmount cleanly so ticker is disposed without leaks.
          await tester.pumpWidget(const SizedBox.shrink());
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'setting negative spacing on MarqueeRender before initial layout does not throw RenderBox was not laid out',
      (tester) async {
        late BuildContext capturedContext;
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (context) {
                capturedContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        const widget = NormalMarquee(
          velocity: 25,
          spacing: -0.25,
          child: SizedBox(width: 200, height: 20),
        );
        final renderObject =
            widget.createRenderObject(capturedContext) as MarqueeRender;
        addTearDown(renderObject.dispose);

        expect(renderObject.hasSize, isFalse);
        expect(() => renderObject.spacing = -0.5, returnsNormally);
      },
    );
  });
}
