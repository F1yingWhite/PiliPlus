import 'dart:ui' as ui;

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/video/video_shot/data.dart';
import 'package:PiliPlus/pages/setting/slide_color_picker.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_threaded_indent_box.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/desktop_header.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/screenshot_layout.dart';
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, SemanticsConfiguration;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _FakePlPlayerController implements PlPlayerController {
  @override
  final RxBool showPreview = false.obs;

  @override
  LoadingState<VideoShotData>? videoShot;

  @override
  final RxBool isFullScreen = false.obs;

  @override
  bool isVertical = false;

  @override
  final RxnInt previewIndex = RxnInt();

  @override
  double? hoverDx;

  @override
  final RxInt seekPosition = RxInt(0);

  @override
  final Map<String, ui.Image?> previewCache = <String, ui.Image?>{};

  @override
  int previewGen = 0;

  @override
  ui.Image? getPreviewImage(String url) => previewCache[url];

  @override
  bool storePreviewImage(
    String url,
    ui.Image image,
    int gen, {
    bool retainHandle = false,
  }) {
    previewCache[url] = image;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapApp(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: child,
    ),
  );
}

void main() {
  group('DesktopHeader', () {
    testWidgets(
      'initializes hit-testing and pan recognizer on first mount without didUpdateWidget',
      (tester) async {
        var panStartCount = 0;

        await tester.pumpWidget(
          _wrapApp(
            Align(
              alignment: Alignment.topLeft,
              child: DesktopHeader(
                onPanStart: () => panStartCount++,
                child: const SizedBox(width: 240, height: 60),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);

        // SizedBox does not hit-test itself, so DesktopHeader must hit-test self
        // immediately on initial mount when onPanStart is non-null.
        final renderObj = tester.renderObject<RenderBox>(
          find.byType(DesktopHeader),
        );
        final hitResult = BoxHitTestResult();
        expect(
          renderObj.hitTest(hitResult, position: const Offset(120, 30)),
          isTrue,
        );

        // A pan gesture must immediately trigger onPanStart without any prior
        // widget update.
        await tester.drag(find.byType(DesktopHeader), const Offset(50, 12));
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(panStartCount, 1);
      },
    );

    testWidgets(
      'null onPanStart disables hitTestSelf and toggling callback works cleanly',
      (tester) async {
        var panStartCount = 0;

        await tester.pumpWidget(
          _wrapApp(
            const Align(
              alignment: Alignment.topLeft,
              child: DesktopHeader(
                onPanStart: null,
                child: SizedBox(width: 240, height: 60),
              ),
            ),
          ),
        );

        final renderObj = tester.renderObject<RenderBox>(
          find.byType(DesktopHeader),
        );
        expect(
          renderObj.hitTest(
            BoxHitTestResult(),
            position: const Offset(120, 30),
          ),
          isFalse,
        );

        // Enable onPanStart via updateRenderObject.
        await tester.pumpWidget(
          _wrapApp(
            Align(
              alignment: Alignment.topLeft,
              child: DesktopHeader(
                onPanStart: () => panStartCount++,
                child: const SizedBox(width: 240, height: 60),
              ),
            ),
          ),
        );
        expect(
          renderObj.hitTest(
            BoxHitTestResult(),
            position: const Offset(120, 30),
          ),
          isTrue,
        );
        await tester.drag(find.byType(DesktopHeader), const Offset(40, 0));
        await tester.pump();
        expect(panStartCount, 1);

        // Disable again and unmount cleanly.
        await tester.pumpWidget(
          _wrapApp(
            const Align(
              alignment: Alignment.topLeft,
              child: DesktopHeader(
                onPanStart: null,
                child: SizedBox(width: 240, height: 60),
              ),
            ),
          ),
        );
        expect(
          renderObj.hitTest(
            BoxHitTestResult(),
            position: const Offset(120, 30),
          ),
          isFalse,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('ScreenshotLayout', () {
    testWidgets(
      'hits child inside bounds and does not hit child in empty space below it',
      (tester) async {
        var childTaps = 0;
        var backgroundTaps = 0;
        const childKey = Key('screenshot-child');

        // Parent 600x400 => childWidth = min(600/3, 350) = 200.
        // Child height = 60 (< width = 200) so dy in [60, 200) catches any
        // dy < width regression as well as unbounded dy checks.
        await tester.pumpWidget(
          _wrapApp(
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 600,
                height: 400,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => backgroundTaps++,
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Positioned.fill(
                      child: ScreenshotLayout(
                        color: Colors.black,
                        child: GestureDetector(
                          key: childKey,
                          behavior: HitTestBehavior.opaque,
                          onTap: () => childTaps++,
                          child: const SizedBox(height: 60),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);

        final layoutRender = tester.renderObject<RenderBox>(
          find.byType(ScreenshotLayout),
        );
        final childRect = tester.getRect(find.byKey(childKey));
        final layoutTopLeft = tester.getTopLeft(find.byType(ScreenshotLayout));

        expect(childRect.width, 200);
        expect(childRect.height, 60);

        // 1. Inside child bounds -> hits child, not background.
        final insideGlobal = childRect.center;
        final insideLocal = insideGlobal - layoutTopLeft;
        expect(
          layoutRender.hitTest(BoxHitTestResult(), position: insideLocal),
          isTrue,
        );
        await tester.tapAt(insideGlobal);
        await tester.pump();
        expect(childTaps, 1);
        expect(backgroundTaps, 0);

        // 2. Directly at bottom edge (dy == child.size.height) and below child
        // (dy == 80, where height < dy < width) -> must NOT hit ScreenshotLayout.
        for (final extraDy in const <double>[0.0, 20.0, 80.0]) {
          final belowGlobal = Offset(
            childRect.center.dx,
            childRect.bottom + extraDy,
          );
          final belowLocal = belowGlobal - layoutTopLeft;
          expect(
            layoutRender.hitTest(BoxHitTestResult(), position: belowLocal),
            isFalse,
            reason: 'dy below child by $extraDy should not hit ScreenshotLayout',
          );

          final prevBgTaps = backgroundTaps;
          await tester.tapAt(belowGlobal);
          await tester.pump();
          expect(childTaps, 1);
          expect(backgroundTaps, prevBgTaps + 1);
        }

        // 3. Above child and to the left of child -> must NOT hit child.
        final aboveGlobal = Offset(childRect.center.dx, childRect.top - 20);
        final leftGlobal = Offset(childRect.left - 40, childRect.center.dy);
        expect(
          layoutRender.hitTest(
            BoxHitTestResult(),
            position: aboveGlobal - layoutTopLeft,
          ),
          isFalse,
        );
        expect(
          layoutRender.hitTest(
            BoxHitTestResult(),
            position: leftGlobal - layoutTopLeft,
          ),
          isFalse,
        );
        await tester.tapAt(aboveGlobal);
        await tester.pump();
        await tester.tapAt(leftGlobal);
        await tester.pump();
        expect(childTaps, 1);
      },
    );
  });

  group('ReplyThreadedIndentBox', () {
    const palette = <Color>[
      Colors.red,
      Colors.orange,
      Colors.yellow,
      Colors.green,
      Colors.blue,
      Colors.indigo,
      Colors.purple,
    ];

    testWidgets(
      'paints cleanly at indentDepth >= 7 including left-drag offset with lineX < -halfLineW and reports indentDepth semantics',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          for (final depth in const <int>[8, 12]) {
            var scrollLeftCalls = 0;

            // Position shifted left inside Stack so that during left drag
            // (_dragDelta == -60), lineX = offset.dx + (depth + 1) * 8 - 60 - 1.5
            // becomes strictly < -_halfLineW (-1.5), exercising the else paint branch
            // at indentDepth >= palette.length (7).
            final shiftLeft =
                -((depth + 1) * RenderReplyThreadedIndentBox.indentStep - 40);

            await tester.pumpWidget(
              _wrapApp(
                SizedBox(
                  width: 400,
                  height: 80,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: shiftLeft,
                        top: 0,
                        width: 460,
                        height: 64,
                        child: ReplyThreadedIndentBox(
                          depth: depth,
                          colors: palette,
                          divColor: Colors.grey,
                          onScrollLeft: () => scrollLeftCalls++,
                          child: Semantics(
                            textDirection: TextDirection.ltr,
                            child: const SizedBox(height: 64),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull);

            final boxFinder = find.byType(ReplyThreadedIndentBox);
            final renderObj = tester.renderObject<RenderReplyThreadedIndentBox>(
              boxFinder,
            );

            // RenderObject.depth in the tree differs from indentDepth; semantics
            // must report '第${indentDepth + 1}层', never RenderObject.depth.
            expect(renderObj.depth, isNot(equals(depth)));
            final config = SemanticsConfiguration();
            renderObj.describeSemanticsConfiguration(config);
            expect(config.label, '第${depth + 1}层');
            final semanticsNode = tester.getSemantics(boxFinder);
            expect(semanticsNode.label, '第${depth + 1}层');

            // Start a horizontal left drag well inside the child area so the drag
            // recognizer wins, pump mid-drag so paint() runs with _dragDelta == -60
            // and lineX < -_halfLineW, then release.
            final rect = tester.getRect(boxFinder);
            final dragStart = Offset(rect.right - 40, rect.center.dy);
            final gesture = await tester.startGesture(dragStart);
            await tester.pump();
            await gesture.moveBy(const Offset(-20, 0));
            await tester.pump();
            await gesture.moveBy(const Offset(-80, 0));
            await tester.pump();
            expect(tester.takeException(), isNull);

            await gesture.up();
            await tester.pump();
            expect(tester.takeException(), isNull);
            expect(scrollLeftCalls, 1);
          }
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'paints cleanly at normal offset (lineX >= -halfLineW) for indentDepth 8 and 12 with ancestor dots',
      (tester) async {
        for (final depth in const <int>[8, 12]) {
          await tester.pumpWidget(
            _wrapApp(
              SizedBox(
                width: 360,
                height: 64,
                child: ReplyThreadedIndentBox(
                  depth: depth,
                  colors: palette,
                  divColor: Colors.black12,
                  child: Semantics(
                    textDirection: TextDirection.ltr,
                    child: const SizedBox(height: 64),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('SlideColorPicker', () {
    testWidgets(
      'uppercases lowercase hex input cleanly without selection errors and updates RGB',
      (tester) async {
        Color? confirmedColor;

        await tester.pumpWidget(
          GetMaterialApp(
            home: Scaffold(
              body: SlideColorPicker(
                color: const Color(0xFF000000),
                onChanged: (color) => confirmedColor = color,
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);

        final textFieldFinder = find.byType(TextField);
        await tester.tap(textFieldFinder);
        await tester.pump();

        // Enter lowercase hex characters; SlideColorPicker uppercases them
        // via TextEditingValue.copyWith without invalidating selection.
        await tester.enterText(textFieldFinder, 'a1b2c3');
        await tester.pump();
        expect(tester.takeException(), isNull);

        final textField = tester.widget<TextField>(textFieldFinder);
        final controller = textField.controller!;
        expect(controller.text, 'A1B2C3');
        expect(controller.selection.isValid, isTrue);
        expect(controller.selection.baseOffset, inInclusiveRange(0, 6));
        expect(controller.selection.extentOffset, inInclusiveRange(0, 6));

        // RGB sliders should reflect 0xA1 (161), 0xB2 (178), 0xC3 (195).
        expect(find.text('161'), findsOneWidget);
        expect(find.text('178'), findsOneWidget);
        expect(find.text('195'), findsOneWidget);

        // Also test mid-string editing with a collapsed selection in the middle
        // and lowercase character insertion.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'a1f2c3',
            selection: TextSelection.collapsed(offset: 3),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(controller.text, 'A1F2C3');
        expect(controller.selection, const TextSelection.collapsed(offset: 3));

        // Confirm button reports the parsed color.
        await tester.tap(find.text('确定'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(confirmedColor, const Color(0xFFA1F2C3));
      },
    );
  });

  group('buildSeekPreviewWidget', () {
    const sampleUrl = 'https://example.com/videoshot_0.jpg';

    Widget buildPreviewHarness(
      _FakePlPlayerController controller,
      Size containerSize,
    ) {
      return _wrapApp(
        SizedBox(
          width: containerSize.width > 0 ? containerSize.width : 100,
          height: containerSize.height > 0 ? containerSize.height : 200,
          child: Stack(
            children: [
              buildSeekPreviewWidget(
                controller,
                () => containerSize,
                () => true,
              ),
            ],
          ),
        ),
      );
    }

    testWidgets(
      'returns SizedBox.shrink cleanly for empty image list, imgXLen == 0, and imgYLen == 0',
      (tester) async {
        final invalidDatasets = <VideoShotData>[
          // Empty data.image
          VideoShotData(
            imgXLen: 10,
            imgYLen: 10,
            imgXSize: 160,
            imgYSize: 90,
            image: <String>[],
            index: <int>[0, 10],
          ),
          // imgXLen == 0
          VideoShotData(
            imgXLen: 0,
            imgYLen: 10,
            imgXSize: 160,
            imgYSize: 90,
            image: <String>[sampleUrl],
            index: <int>[0, 10],
          ),
          // imgYLen == 0
          VideoShotData(
            imgXLen: 10,
            imgYLen: 0,
            imgXSize: 160,
            imgYSize: 90,
            image: <String>[sampleUrl],
            index: <int>[0, 10],
          ),
        ];

        for (final data in invalidDatasets) {
          final controller = _FakePlPlayerController()
            ..showPreview.value = true
            ..previewIndex.value = 0
            ..hoverDx = 60.0
            ..videoShot = Success<VideoShotData>(data)
            ..previewCache[sampleUrl] = null;

          await tester.pumpWidget(
            buildPreviewHarness(controller, const Size(400, 240)),
          );
          await tester.pump();

          expect(tester.takeException(), isNull);
          expect(find.byType(VideoShotImage), findsNothing);
          expect(find.byType(Positioned), findsNothing);
        }
      },
    );

    testWidgets(
      'handles imgYSize == 0 without NaN or division-by-zero in hovering Positioned calculation',
      (tester) async {
        for (final imgXSize in const <double>[0.0, 160.0]) {
          final controller = _FakePlPlayerController()
            ..showPreview.value = true
            ..previewIndex.value = 0
            ..hoverDx = 120.0
            ..seekPosition.value = 42
            ..videoShot = Success<VideoShotData>(
              VideoShotData(
                imgXLen: 10,
                imgYLen: 10,
                imgXSize: imgXSize,
                imgYSize: 0.0,
                image: <String>[sampleUrl],
                index: <int>[0, 10],
              ),
            )
            // Pre-populate null cache entry so VideoShotImage avoids network IO.
            ..previewCache[sampleUrl] = null;

          await tester.pumpWidget(
            buildPreviewHarness(controller, const Size(400, 240)),
          );
          await tester.pump();

          expect(tester.takeException(), isNull);
          final positioned = tester.widget<Positioned>(find.byType(Positioned));
          expect(positioned.left, isNotNull);
          expect(positioned.left!.isFinite, isTrue);
          expect(positioned.left!.isNaN, isFalse);
          // width falls back to 0.0 => left = clampDouble(120 + 20, 20, 380) = 140.0
          expect(positioned.left, 140.0);
        }
      },
    );

    testWidgets(
      'handles tiny maxWidth cleanly without clampDouble ArgumentError',
      (tester) async {
        for (final maxWidth in const <double>[0.0, 10.0, 30.0]) {
          final controller = _FakePlPlayerController()
            ..showPreview.value = true
            ..previewIndex.value = 0
            ..hoverDx = 50.0
            ..seekPosition.value = 15
            ..videoShot = Success<VideoShotData>(
              VideoShotData(
                imgXLen: 10,
                imgYLen: 10,
                imgXSize: 160.0,
                imgYSize: 90.0,
                image: <String>[sampleUrl],
                index: <int>[0, 10],
              ),
            )
            ..previewCache[sampleUrl] = null;

          await tester.pumpWidget(
            buildPreviewHarness(controller, Size(maxWidth, 240)),
          );
          await tester.pump();

          expect(tester.takeException(), isNull);
          final positioned = tester.widget<Positioned>(find.byType(Positioned));
          expect(positioned.left, isNotNull);
          expect(positioned.left!.isFinite, isTrue);
          expect(positioned.left!.isNaN, isFalse);
          // When maxWidth - width - 20 < 20, maxLeft clamps to 20.0.
          expect(positioned.left, 20.0);
        }
      },
    );
  });
}
