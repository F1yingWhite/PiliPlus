import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/button/more_btn.dart';
import 'package:PiliPlus/common/widgets/button/toolbar_icon_button.dart';
import 'package:PiliPlus/common/widgets/custom_toast.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/pages/setting/widgets/dual_slider_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart' show buildDmChart;
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _FakeVideoDetailController extends Fake implements VideoDetailController {
  @override
  final RxList<ViewPointSegment> viewPointList = <ViewPointSegment>[].obs;

  @override
  final RxBool showVP = false.obs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-ai-regression-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
  });

  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.video.clear();
    await GStorage.localCache.clear();
    Get.reset();
  });

  tearDownAll(() async {
    Get.reset();
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('1. DanmakuOptions.get invalid speed fallback', () {
    test(
      'falls back to speed 1.0 for zero, negative, NaN, and infinite speeds',
      () {
        final expectedDuration = DanmakuOptions.danmakuDuration;
        final expectedStaticDuration = DanmakuOptions.danmakuStaticDuration;
        expect(expectedDuration.isFinite && expectedDuration > 0, isTrue);
        expect(
          expectedStaticDuration.isFinite && expectedStaticDuration > 0,
          isTrue,
        );

        for (final invalidSpeed in const <double>[
          0.0,
          -0.0,
          -2.0,
          double.nan,
          double.infinity,
          double.negativeInfinity,
        ]) {
          final option = DanmakuOptions.get(
            notFullscreen: true,
            speed: invalidSpeed,
          );
          expect(
            option.duration.isFinite && option.duration > 0,
            isTrue,
            reason: 'Expected finite positive duration for speed=$invalidSpeed',
          );
          expect(
            option.staticDuration.isFinite && option.staticDuration > 0,
            isTrue,
            reason:
                'Expected finite positive staticDuration for speed=$invalidSpeed',
          );
          expect(option.duration, closeTo(expectedDuration, 1e-9));
          expect(option.staticDuration, closeTo(expectedStaticDuration, 1e-9));
        }
      },
    );

    test('scales duration and staticDuration inversely for valid positive speeds', () {
      final option2x = DanmakuOptions.get(notFullscreen: false, speed: 2.0);
      expect(
        option2x.duration,
        closeTo(DanmakuOptions.danmakuDuration / 2.0, 1e-9),
      );
      expect(
        option2x.staticDuration,
        closeTo(DanmakuOptions.danmakuStaticDuration / 2.0, 1e-9),
      );
    });
  });

  group('2. buildDmChart edge-case safety', () {
    testWidgets(
      'renders SizedBox.shrink cleanly for empty dmTrend without StateError',
      (tester) async {
        final controller = _FakeVideoDetailController();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 300,
                height: 40,
                child: buildDmChart(Colors.blue, const <double>[], controller),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(LineChart), findsNothing);
        final shrinkBox = tester.widget<SizedBox>(
          find.descendant(
            of: find.byType(Scaffold),
            matching: find.byWidgetPredicate(
              (w) => w is SizedBox && w.width == 0.0 && w.height == 0.0,
            ),
          ),
        );
        expect(shrinkBox.width, 0.0);
        expect(shrinkBox.height, 0.0);
      },
    );

    testWidgets(
      'renders single-element [0.0], [5.0], and all-zero lists without maxX==0 or maxY==0 crash',
      (tester) async {
        final controller = _FakeVideoDetailController();

        final cases = <(List<double>, double, double)>[
          (<double>[0.0], 1.0, 1.0),
          (<double>[5.0], 1.0, 5.0),
          (<double>[0.0, 0.0, 0.0], 2.0, 1.0),
          (<double>[1.0, 3.0, 2.0], 2.0, 3.0),
        ];

        for (final (trend, expectedMaxX, expectedMaxY) in cases) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 300,
                    height: 40,
                    child: buildDmChart(Colors.pink, trend, controller),
                  ),
                ),
              ),
            ),
          );

          expect(
            tester.takeException(),
            isNull,
            reason: 'Expected no exception for trend=$trend',
          );
          final chart = tester.widget<LineChart>(find.byType(LineChart));
          expect(chart.data.maxX, expectedMaxX);
          expect(chart.data.maxY, expectedMaxY);
          expect(chart.data.maxX, greaterThanOrEqualTo(1.0));
          expect(chart.data.maxY, greaterThanOrEqualTo(1.0));
        }

        // Also verify viewPointList + showVP margin branch renders cleanly.
        controller.viewPointList.add(const ViewPointSegment(end: 10));
        controller.showVP.value = true;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 300,
                  height: 60,
                  child: buildDmChart(Colors.pink, const <double>[2.0], controller),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(LineChart), findsOneWidget);
      },
    );
  });

  group('3. SliderDialog & DualSliderDialog out-of-range and NaN clamping', () {
    testWidgets(
      'SliderDialog clamps values below min, above max, NaN, and infinities without assertion errors',
      (tester) async {
        const double min = 0.0;
        const double max = 10.0;
        final cases = <(double, double)>[
          (-5.0, min),
          (999.0, max),
          (double.nan, min),
          (double.negativeInfinity, min),
          (double.infinity, max),
          (4.5, 4.5),
        ];

        for (final (storedValue, expectedClamped) in cases) {
          double? poppedResult;
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () async {
                        poppedResult = await showDialog<double>(
                          context: context,
                          builder: (_) => SliderDialog(
                            value: storedValue,
                            title: const Text('Test Slider'),
                            min: min,
                            max: max,
                            divisions: 20,
                          ),
                        );
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();

          expect(
            tester.takeException(),
            isNull,
            reason: 'Expected zero assertions for SliderDialog value=$storedValue',
          );
          final slider = tester.widget<Slider>(find.byType(Slider));
          expect(slider.value, expectedClamped);
          expect(slider.value, inInclusiveRange(min, max));

          await tester.tap(find.text('确定'));
          await tester.pumpAndSettle();
          expect(poppedResult, expectedClamped);
        }
      },
    );

    testWidgets(
      'DualSliderDialog clamps value1 and value2 below min, above max, and NaN without assertion errors',
      (tester) async {
        const double min = 1.0;
        const double max = 5.0;
        final cases = <(double, double, double, double)>[
          (-5.0, 999.0, min, max),
          (999.0, -5.0, max, min),
          (double.nan, double.nan, min, min),
          (double.nan, 999.0, min, max),
          (-10.0, double.nan, min, min),
          (double.negativeInfinity, double.infinity, min, max),
        ];

        for (final (v1, v2, expected1, expected2) in cases) {
          (double, double)? poppedResult;
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () async {
                        poppedResult = await showDialog<(double, double)>(
                          context: context,
                          builder: (_) => DualSliderDialog(
                            value1: v1,
                            value2: v2,
                            title: const Text('Test Dual Slider'),
                            description1: const Text('First'),
                            description2: const Text('Second'),
                            min: min,
                            max: max,
                            divisions: 8,
                          ),
                        );
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();

          expect(
            tester.takeException(),
            isNull,
            reason: 'Expected zero assertions for DualSliderDialog ($v1, $v2)',
          );
          final sliders = tester.widgetList<Slider>(find.byType(Slider)).toList();
          expect(sliders, hasLength(2));
          expect(sliders[0].value, expected1);
          expect(sliders[1].value, expected2);

          await tester.tap(find.text('确定'));
          await tester.pumpAndSettle();
          expect(poppedResult, (expected1, expected2));
        }
      },
    );
  });

  group('4. CustomToast, LoadingWidget, NotifyWarning null dialogTheme & liveRegion', () {
    ThemeData themeWithNullDialogBg() {
      final base = ThemeData(useMaterial3: true);
      return base.copyWith(
        dialogTheme: const DialogThemeData(backgroundColor: null),
      );
    }

    testWidgets(
      'CustomToast renders cleanly with null dialogTheme.backgroundColor and exposes liveRegion semantics',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: themeWithNullDialogBg(),
              home: const Scaffold(
                body: Center(child: CustomToast('操作成功')),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.text('操作成功'), findsOneWidget);

          final liveSemantics = find.descendant(
            of: find.byType(CustomToast),
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.liveRegion == true,
            ),
          );
          expect(liveSemantics, findsOneWidget);
          expect(
            tester.getSemantics(liveSemantics),
            matchesSemantics(isLiveRegion: true, label: '操作成功'),
          );
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'LoadingWidget falls back to surfaceContainerHigh when dialogTheme.backgroundColor is null and exposes liveRegion',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        final theme = themeWithNullDialogBg();
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: const Scaffold(
                body: Center(child: LoadingWidget('正在加载')),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.text('正在加载'), findsOneWidget);

          final container = tester.widget<Container>(
            find.descendant(
              of: find.byType(LoadingWidget),
              matching: find.byType(Container),
            ),
          );
          final decoration = container.decoration as BoxDecoration;
          expect(decoration.color, isNotNull);
          expect(decoration.color, theme.colorScheme.surfaceContainerHigh);

          final liveSemantics = find.descendant(
            of: find.byType(LoadingWidget),
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.liveRegion == true,
            ),
          );
          expect(liveSemantics, findsOneWidget);
          final semanticsNode = tester.getSemantics(liveSemantics);
          expect(semanticsNode.flagsCollection.isLiveRegion, isTrue);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'NotifyWarning falls back to surfaceContainerHigh when dialogTheme.backgroundColor is null and exposes liveRegion',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        final theme = themeWithNullDialogBg();
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: const Scaffold(
                body: Center(child: NotifyWarning('网络连接异常')),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.text('网络连接异常'), findsOneWidget);

          final container = tester.widget<Container>(
            find.descendant(
              of: find.byType(NotifyWarning),
              matching: find.byType(Container),
            ),
          );
          final decoration = container.decoration as BoxDecoration;
          expect(decoration.color, isNotNull);
          expect(decoration.color, theme.colorScheme.surfaceContainerHigh);

          final liveSemantics = find.descendant(
            of: find.byType(NotifyWarning),
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.liveRegion == true,
            ),
          );
          expect(liveSemantics, findsOneWidget);
          expect(
            tester.getSemantics(liveSemantics),
            matchesSemantics(isLiveRegion: true, label: '网络连接异常'),
          );
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });

  group('5. iconButton explicit color preservation with non-null context', () {
    testWidgets(
      'preserves explicit bgColor and iconColor when context is provided, and falls back only when omitted',
      (tester) async {
        const customBg = Color(0xFF123456);
        const customIcon = Color(0xFFABCDEF);
        late ColorScheme capturedScheme;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  capturedScheme = ColorScheme.of(context);
                  return Row(
                    children: [
                      KeyedSubtree(
                        key: const ValueKey<String>('both-explicit'),
                        child: iconButton(
                          context: context,
                          icon: const Icon(Icons.play_arrow),
                          onPressed: () {},
                          bgColor: customBg,
                          iconColor: customIcon,
                        ),
                      ),
                      KeyedSubtree(
                        key: const ValueKey<String>('fallback-defaults'),
                        child: iconButton(
                          context: context,
                          icon: const Icon(Icons.pause),
                          onPressed: () {},
                        ),
                      ),
                      KeyedSubtree(
                        key: const ValueKey<String>('partial-bg-only'),
                        child: iconButton(
                          context: context,
                          icon: const Icon(Icons.stop),
                          onPressed: () {},
                          bgColor: customBg,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);

        final bothBtn = tester.widget<IconButton>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('both-explicit')),
            matching: find.byType(IconButton),
          ),
        );
        expect(bothBtn.style?.backgroundColor?.resolve(<WidgetState>{}), customBg);
        expect(bothBtn.style?.foregroundColor?.resolve(<WidgetState>{}), customIcon);

        final fallbackBtn = tester.widget<IconButton>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('fallback-defaults')),
            matching: find.byType(IconButton),
          ),
        );
        expect(
          fallbackBtn.style?.backgroundColor?.resolve(<WidgetState>{}),
          capturedScheme.secondaryContainer,
        );
        expect(
          fallbackBtn.style?.foregroundColor?.resolve(<WidgetState>{}),
          capturedScheme.onSecondaryContainer,
        );

        final partialBtn = tester.widget<IconButton>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('partial-bg-only')),
            matching: find.byType(IconButton),
          ),
        );
        expect(partialBtn.style?.backgroundColor?.resolve(<WidgetState>{}), customBg);
        expect(
          partialBtn.style?.foregroundColor?.resolve(<WidgetState>{}),
          capturedScheme.onSecondaryContainer,
        );
      },
    );
  });

  group('6. moreTextButton & ToolbarIconButton touch target and Semantics', () {
    testWidgets(
      'moreTextButton enforces >= 40px touch target height and button Semantics',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        var tapped = false;
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: moreTextButton(
                    text: '查看更多',
                    onTap: () => tapped = true,
                  ),
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          final inkWellFinder = find.byType(InkWell);
          expect(inkWellFinder, findsOneWidget);
          final size = tester.getSize(inkWellFinder);
          expect(size.height, greaterThanOrEqualTo(40.0));

          final buttonSemantics = find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.button == true &&
                w.properties.label == '查看更多',
          );
          expect(buttonSemantics, findsOneWidget);
          final node = tester.getSemantics(buttonSemantics);
          expect(node.flagsCollection.isButton, isTrue);

          await tester.tap(inkWellFinder);
          await tester.pump();
          expect(tapped, isTrue);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'ToolbarIconButton enforces >= 40px touch target and exposes selected Semantics',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        var pressCount = 0;
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Row(
                  children: [
                    ToolbarIconButton(
                      key: const ValueKey<String>('selected-toolbar-btn'),
                      icon: const Icon(Icons.subtitles),
                      selected: true,
                      tooltip: '字幕',
                      onPressed: () => pressCount++,
                    ),
                    ToolbarIconButton(
                      key: const ValueKey<String>('unselected-toolbar-btn'),
                      icon: const Icon(Icons.closed_caption),
                      selected: false,
                      tooltip: '弹幕',
                      onPressed: () => pressCount++,
                    ),
                  ],
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);

          final selectedFinder = find.byKey(
            const ValueKey<String>('selected-toolbar-btn'),
          );
          final unselectedFinder = find.byKey(
            const ValueKey<String>('unselected-toolbar-btn'),
          );

          final selectedSize = tester.getSize(selectedFinder);
          expect(selectedSize.width, greaterThanOrEqualTo(40.0));
          expect(selectedSize.height, greaterThanOrEqualTo(40.0));

          final unselectedSize = tester.getSize(unselectedFinder);
          expect(unselectedSize.width, greaterThanOrEqualTo(40.0));
          expect(unselectedSize.height, greaterThanOrEqualTo(40.0));

          final selectedSemantics = find.descendant(
            of: selectedFinder,
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.selected == true,
            ),
          );
          expect(selectedSemantics, findsOneWidget);
          expect(
            tester.getSemantics(selectedSemantics).flagsCollection.isSelected,
            Tristate.isTrue,
          );

          final unselectedSemantics = find.descendant(
            of: unselectedFinder,
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.selected == false,
            ),
          );
          expect(unselectedSemantics, findsOneWidget);
          expect(
            tester.getSemantics(unselectedSemantics).flagsCollection.isSelected,
            Tristate.isFalse,
          );

          await tester.tap(selectedFinder);
          await tester.pump();
          expect(pressCount, 1);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });

  group('7. HomeTabType.ctrOrNull without GetX registration', () {
    test('returns null cleanly without throwing for every HomeTabType', () {
      Get.reset();
      for (final tab in HomeTabType.values) {
        expect(
          () => tab.ctrOrNull,
          returnsNormally,
          reason: 'Expected ctrOrNull not to throw for $tab',
        );
        expect(
          tab.ctrOrNull,
          isNull,
          reason: 'Expected null ctrOrNull when unregistered for $tab',
        );
      }
    });
  });

  group('8. Pref springDescription, subtitleFontWeight, cacheVideoFit, bufferSize, bufferSec validation', () {
    test(
      'Pref.springDescription rejects invalid length, non-positive, non-finite, and wrong-type values',
      () async {
        const expectedDefault = <double>[
          1.0,
          438.64908449286037,
          41.88790204786391,
        ];

        for (final bad in <Object>[
          <double>[],
          <double>[1.0, 2.0],
          <double>[0.0, 100.0, 10.0],
          <double>[-1.0, 100.0, 10.0],
          <double>[1.0, 0.0, 10.0],
          <double>[1.0, 100.0, -5.0],
          <double>[double.nan, 100.0, 10.0],
          <double>[1.0, double.infinity, 10.0],
          <double>[1.0, 100.0, double.negativeInfinity],
          'not-a-list',
        ]) {
          await GStorage.setting.put(SettingBoxKey.springDescription, bad);
          expect(
            Pref.springDescription,
            expectedDefault,
            reason: 'Expected default springDescription for bad=$bad',
          );
        }

        await GStorage.setting.put(
          SettingBoxKey.springDescription,
          <double>[0.5, 200.0, 25.0],
        );
        expect(Pref.springDescription, <double>[0.5, 200.0, 25.0]);
      },
    );

    test(
      'Pref.subtitleFontWeight and Pref.cacheVideoFit clamp out-of-bounds ints and handle wrong types',
      () async {
        await GStorage.setting.put(SettingBoxKey.subtitleFontWeight, -10);
        expect(Pref.subtitleFontWeight, 0);

        await GStorage.setting.put(SettingBoxKey.subtitleFontWeight, 999);
        expect(Pref.subtitleFontWeight, FontWeight.values.length - 1);

        await GStorage.setting.put(SettingBoxKey.subtitleFontWeight, 'bad');
        expect(Pref.subtitleFontWeight, 5);

        await GStorage.setting.put(SettingBoxKey.subtitleFontWeight, 3);
        expect(Pref.subtitleFontWeight, 3);

        await GStorage.video.put(VideoBoxKey.cacheVideoFit, -5);
        expect(Pref.cacheVideoFit, 0);

        await GStorage.video.put(VideoBoxKey.cacheVideoFit, 999);
        expect(Pref.cacheVideoFit, VideoFitType.values.length - 1);

        await GStorage.video.put(VideoBoxKey.cacheVideoFit, 'bad');
        expect(Pref.cacheVideoFit, 1);

        await GStorage.video.put(VideoBoxKey.cacheVideoFit, 2);
        expect(Pref.cacheVideoFit, 2);
      },
    );

    test(
      'Pref.bufferSize and Pref.bufferSec reject zero, negative, NaN, infinite, and wrong-type values',
      () async {
        for (final bad in const <Object>[
          0,
          0.0,
          -4.0,
          double.nan,
          double.infinity,
          double.negativeInfinity,
          'bad',
        ]) {
          await GStorage.setting.put(SettingBoxKey.bufferSize, bad);
          await GStorage.setting.put(SettingBoxKey.bufferSec, bad);
          expect(
            Pref.bufferSize,
            4.0,
            reason: 'Expected default bufferSize for bad=$bad',
          );
          expect(
            Pref.bufferSec,
            16.0,
            reason: 'Expected default bufferSec for bad=$bad',
          );
        }

        await GStorage.setting.put(SettingBoxKey.bufferSize, 8);
        await GStorage.setting.put(SettingBoxKey.bufferSec, 24.5);
        expect(Pref.bufferSize, 8.0);
        expect(Pref.bufferSec, 24.5);
      },
    );

    test(
      'Pref.initBuffer and Pref.initLiveBuffer produce valid positive numeric strings even with corrupted Hive values',
      () async {
        await GStorage.setting.put(SettingBoxKey.bufferSize, -10.0);
        await GStorage.setting.put(SettingBoxKey.bufferSec, double.nan);

        final vodBuffer = Pref.initBuffer(1.5);
        expect(vodBuffer['cache'], 'yes');
        expect(double.parse(vodBuffer['cache-secs']!), closeTo(24.0, 1e-3));
        expect(
          double.parse(vodBuffer['demuxer-hysteresis-secs']!),
          closeTo(16.0, 1e-3),
        );
        expect(int.parse(vodBuffer['demuxer-max-bytes']!), 4 * 0x100000);
        expect(int.parse(vodBuffer['demuxer-max-back-bytes']!), 4 * 0x100000);

        final liveBuffer = Pref.initLiveBuffer();
        expect(liveBuffer['cache'], 'yes');
        expect(int.parse(liveBuffer['demuxer-max-bytes']!), 8 * 0x100000);
        expect(liveBuffer['demuxer-max-back-bytes'], '0');
      },
    );
  });

  group('9. _DeferredBox keyAt and getAt out-of-bounds safety', () {
    test(
      'returns null cleanly for negative and out-of-range indices before Hive attaches',
      () async {
        final proxy = GStorage.historyWord;

        // Before Hive attaches, out-of-bounds reads on empty staged map return null.
        expect(proxy.keyAt(-1), isNull);
        expect(proxy.keyAt(0), isNull);
        expect(proxy.keyAt(99), isNull);
        expect(proxy.getAt(-1), isNull);
        expect(proxy.getAt(0), isNull);
        expect(proxy.getAt(99), isNull);

        // Stage one entry synchronously before the async Hive open completes.
        final putFuture = proxy.put('search_0', 'flutter');
        expect(proxy.keyAt(-1), isNull);
        expect(proxy.keyAt(0), 'search_0');
        expect(proxy.keyAt(1), isNull);
        expect(proxy.getAt(-1), isNull);
        expect(proxy.getAt(0), 'flutter');
        expect(proxy.getAt(1), isNull);

        // Ensure the deferred box finishes attaching cleanly before tearDownAll.
        await putFuture;
        final attached = await GStorage.ensureHistoryWordBox();
        expect(attached, isNotNull);
        expect(GStorage.historyWord.get('search_0'), 'flutter');
      },
    );
  });
}
