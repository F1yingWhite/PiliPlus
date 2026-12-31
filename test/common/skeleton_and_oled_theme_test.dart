import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/widgets/animated_height.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero_dialog_route.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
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

bool _isNonZeroRgb(Color color) {
  return color.r > 0 || color.g > 0 || color.b > 0;
}

void main() {
  group('Skeleton', () {
    testWidgets(
      'renders inside RepaintBoundary and animates smoothly across Light, Dark, and Pure Black OLED themes',
      (WidgetTester tester) async {
        final lightTheme = ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.pink,
            brightness: Brightness.light,
          ),
        );
        final darkTheme = _buildBaseDarkTheme();
        final oledTheme = ThemeUtils.darkenTheme(darkTheme);
        expect(oledTheme.colorScheme.surface, Colors.black);

        for (final theme in <ThemeData>[lightTheme, darkTheme, oledTheme]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: const Scaffold(
                body: Center(
                  child: Skeleton(
                    child: SizedBox(
                      width: 180,
                      height: 100,
                      child: ColoredBox(color: Colors.grey),
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);

          final skeletonFinder = find.byType(Skeleton);
          expect(skeletonFinder, findsOneWidget);
          expect(
            find.descendant(
              of: skeletonFinder,
              matching: find.byType(RepaintBoundary),
            ),
            findsAtLeastNWidgets(1),
          );

          expect(
            find.descendant(
              of: skeletonFinder,
              matching: find.byType(ShaderMask),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: skeletonFinder,
              matching: find.byType(FadeTransition),
            ),
            findsOneWidget,
          );

          // Advance through multiple shimmer frames (period is 1400ms).
          await tester.pump(const Duration(milliseconds: 350));
          expect(tester.takeException(), isNull);
          await tester.pump(const Duration(milliseconds: 700));
          expect(tester.takeException(), isNull);
          await tester.pump(const Duration(milliseconds: 1400));
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'disposes AnimationController and CurvedAnimation cleanly on unmount',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Skeleton(
                child: SizedBox(
                  width: 120,
                  height: 60,
                  child: ColoredBox(color: Colors.grey),
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(Skeleton), findsOneWidget);

        // Unmount Skeleton while its repeating animation is active.
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: SizedBox.shrink())),
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.byType(Skeleton), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('ThemeUtils.darkenTheme', () {
    test(
      'produces Pure Black scaffold/surface with non-zero elevated surfaces and hairline borders',
      () {
        final baseDark = _buildBaseDarkTheme();
        final oled = ThemeUtils.darkenTheme(baseDark);

        // Pure black base surfaces.
        expect(oled.scaffoldBackgroundColor, Colors.black);
        expect(oled.canvasColor, Colors.black);
        expect(oled.colorScheme.surface, Colors.black);
        expect(oled.appBarTheme.backgroundColor, Colors.black);
        expect(oled.navigationRailTheme.backgroundColor, Colors.black);

        // Elevated card/dialog/bottomSheet/popupMenu/nav surfaces stay non-zero.
        final cardColor = oled.cardTheme.color;
        final dialogColor = oled.dialogTheme.backgroundColor;
        final bottomSheetColor = oled.bottomSheetTheme.backgroundColor;
        final popupMenuColor = oled.popupMenuTheme.color;
        final bottomNavColor = oled.bottomNavigationBarTheme.backgroundColor;
        final navBarColor = oled.navigationBarTheme.backgroundColor;

        expect(cardColor, isNotNull);
        expect(dialogColor, isNotNull);
        expect(bottomSheetColor, isNotNull);
        expect(popupMenuColor, isNotNull);
        expect(bottomNavColor, isNotNull);
        expect(navBarColor, isNotNull);

        expect(_isNonZeroRgb(cardColor!), isTrue);
        expect(_isNonZeroRgb(dialogColor!), isTrue);
        expect(_isNonZeroRgb(bottomSheetColor!), isTrue);
        expect(_isNonZeroRgb(popupMenuColor!), isTrue);
        expect(_isNonZeroRgb(bottomNavColor!), isTrue);
        expect(_isNonZeroRgb(navBarColor!), isTrue);

        // Hairline borders on card, dialog, bottom sheet, and popup menu.
        final cardShape = oled.cardTheme.shape;
        final dialogShape = oled.dialogTheme.shape;
        final bottomSheetShape = oled.bottomSheetTheme.shape;
        final popupMenuShape = oled.popupMenuTheme.shape;

        expect(cardShape, isA<RoundedRectangleBorder>());
        expect(dialogShape, isA<RoundedRectangleBorder>());
        expect(bottomSheetShape, isA<RoundedRectangleBorder>());
        expect(popupMenuShape, isA<RoundedRectangleBorder>());

        for (final border in <RoundedRectangleBorder>[
          cardShape! as RoundedRectangleBorder,
          dialogShape! as RoundedRectangleBorder,
          bottomSheetShape! as RoundedRectangleBorder,
          popupMenuShape! as RoundedRectangleBorder,
        ]) {
          expect(border.side.width, greaterThan(0));
          expect(border.side.width, lessThanOrEqualTo(1.0));
          expect(border.side.color.a, greaterThan(0));
        }
      },
    );
  });

  group('AnimatedHeight', () {
    testWidgets(
      'defaults to Curves.easeOutCubic and eases height transitions smoothly',
      (WidgetTester tester) async {
        const duration = Duration(milliseconds: 200);

        Widget buildTree({required bool expand, required double childHeight}) {
          return MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: AnimatedHeightWidget(
                  duration: duration,
                  expand: expand,
                  child: SizedBox(width: 200, height: childHeight),
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(buildTree(expand: false, childHeight: 60));

        final widget = tester.widget<AnimatedHeightWidget>(
          find.byType(AnimatedHeightWidget),
        );
        final inner = tester.widget<AnimatedHeight>(
          find.byType(AnimatedHeight),
        );
        final renderObj = tester.renderObject<RenderAnimatedHeight>(
          find.byType(AnimatedHeight),
        );

        expect(widget.curve, Curves.easeOutCubic);
        expect(widget.curve, isNot(Curves.linear));
        expect(inner.curve, Curves.easeOutCubic);
        expect(renderObj.curve, Curves.easeOutCubic);
        expect(tester.getSize(find.byType(AnimatedHeight)).height, 60.0);

        // Trigger expand with taller child: 60 -> 260 (linear midpoint = 160).
        await tester.pumpWidget(buildTree(expand: true, childHeight: 260));
        await tester.pump(); // record ticker start time at t = 0.0
        await tester.pump(const Duration(milliseconds: 100));

        final midHeight = tester.getSize(find.byType(AnimatedHeight)).height;
        expect(midHeight, greaterThan(160.0));
        expect(midHeight, lessThan(260.0));
        expect(
          midHeight,
          closeTo(60.0 + 200.0 * Curves.easeOutCubic.transform(0.5), 1.0),
        );

        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(AnimatedHeight)).height, 260.0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AnimatedHeightWidgetExt expands from 0 and collapses back to 0 cleanly',
      (WidgetTester tester) async {
        const duration = Duration(milliseconds: 200);

        Widget buildExt({required bool expand}) {
          return MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: AnimatedHeightWidgetExt(
                  duration: duration,
                  expand: expand,
                  child: const SizedBox(width: 200, height: 120),
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(buildExt(expand: false));
        expect(tester.getSize(find.byType(AnimatedHeightExt)).height, 0.0);

        await tester.pumpWidget(buildExt(expand: true));
        await tester.pump(); // record ticker start time at t = 0.0
        await tester.pump(const Duration(milliseconds: 100));
        final midHeight = tester.getSize(find.byType(AnimatedHeightExt)).height;
        expect(midHeight, greaterThan(60.0));
        expect(midHeight, lessThan(120.0));

        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(AnimatedHeightExt)).height, 120.0);

        // Collapse back to 0 and dispose cleanly.
        await tester.pumpWidget(buildExt(expand: false));
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(AnimatedHeightExt)).height, 0.0);

        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('PublishRoute', () {
    test('uses platform default transitionDuration and 220ms reverse duration', () {
      final route = PublishRoute<void>(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const SizedBox.shrink(),
      );

      expect(
        route.transitionDuration,
        PlatformUtils.isDesktop
            ? const Duration(milliseconds: 260)
            : const Duration(milliseconds: 280),
      );
      expect(route.reverseTransitionDuration, const Duration(milliseconds: 220));
    });

    testWidgets(
      'pushes with easeOutCubic, pops with easeInCubic, wraps content in RepaintBoundary, and disposes cleanly',
      (WidgetTester tester) async {
        const contentKey = ValueKey<String>('publish_content');
        late BuildContext rootContext;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (BuildContext context) {
                rootContext = context;
                return const Scaffold(body: Text('Home'));
              },
            ),
          ),
        );

        final route = PublishRoute<void>(
          transitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (context, animation, secondaryAnimation) =>
              const Center(key: contentKey, child: Text('Publish Panel')),
        );

        // Push route.
        Navigator.of(rootContext).push(route);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byKey(contentKey), findsOneWidget);

        final slideFinder = find.ancestor(
          of: find.byKey(contentKey),
          matching: find.byType(SlideTransition),
        );
        expect(slideFinder, findsOneWidget);

        // Content is wrapped in a RepaintBoundary inside SlideTransition.
        expect(
          find.descendant(
            of: slideFinder,
            matching: find.byType(RepaintBoundary),
          ),
          findsAtLeastNWidgets(1),
        );

        // At push t=0.5, easeOutCubic(0.5) = 0.875 => dy = 1.0 - 0.875 = 0.125.
        final pushSlide = tester.widget<SlideTransition>(slideFinder);
        final curved =
            (pushSlide.position as AnimationWithParentMixin<double>).parent
                as CurvedAnimation;
        expect(curved.curve, Curves.easeOutCubic);
        expect(curved.reverseCurve, Curves.easeInCubic);
        expect(curved.isDisposed, isFalse);

        final expectedPushDy = 1.0 - Curves.easeOutCubic.transform(0.5);
        expect(pushSlide.position.value.dx, 0.0);
        expect(pushSlide.position.value.dy, closeTo(expectedPushDy, 0.01));

        // Finish push transition.
        await tester.pumpAndSettle();
        final settledSlide = tester.widget<SlideTransition>(slideFinder);
        expect(settledSlide.position.value, Offset.zero);

        // Pop route and sample halfway through reverse transition (t=0.5).
        Navigator.of(rootContext).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // On reverse, CurvedAnimation evaluates reverseCurve.transform(0.5) =
        // easeInCubic(0.5) = 0.125 => SlideTween(begin: (0,1), end: (0,0)) =>
        // dy = 1.0 - 0.125 = 0.875.
        final popSlide = tester.widget<SlideTransition>(slideFinder);
        final expectedPopDy = 1.0 - Curves.easeInCubic.transform(0.5);
        expect(popSlide.position.value.dy, greaterThan(0.5));
        expect(popSlide.position.value.dy, lessThan(1.0));
        expect(popSlide.position.value.dy, closeTo(expectedPopDy, 0.01));

        // Finish pop so PublishRoute.dispose() disposes _curvedAnimation cleanly.
        await tester.pumpAndSettle();
        expect(find.byKey(contentKey), findsNothing);
        expect(curved.isDisposed, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('HeroDialogRoute', () {
    test('has 300ms transitionDuration and 220ms reverseTransitionDuration', () {
      final route = HeroDialogRoute<void>(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const SizedBox.shrink(),
      );

      expect(route.transitionDuration, const Duration(milliseconds: 300));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 220),
      );
      expect(route.opaque, isFalse);
      expect(route.maintainState, isTrue);
      expect(route.barrierDismissible, isFalse);
      expect(route.barrierColor, isNull);
    });

    testWidgets(
      'pushes and pops smoothly with easeOutCubic FadeTransition',
      (WidgetTester tester) async {
        const viewerKey = ValueKey<String>('hero_viewer');
        late BuildContext rootContext;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (BuildContext context) {
                rootContext = context;
                return const Scaffold(body: Text('Gallery'));
              },
            ),
          ),
        );

        Navigator.of(rootContext).push(
          HeroDialogRoute<void>(
            pageBuilder: (context, animation, secondaryAnimation) =>
                const Center(key: viewerKey, child: Text('Image Viewer')),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        final fadeFinder = find.ancestor(
          of: find.byKey(viewerKey),
          matching: find.byType(FadeTransition),
        );
        expect(fadeFinder, findsOneWidget);
        final midFade = tester.widget<FadeTransition>(fadeFinder);
        expect(
          midFade.opacity.value,
          closeTo(Curves.easeOutCubic.transform(0.5), 0.01),
        );

        await tester.pumpAndSettle();
        expect(find.byKey(viewerKey), findsOneWidget);

        Navigator.of(rootContext).pop();
        await tester.pumpAndSettle();
        expect(find.byKey(viewerKey), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
