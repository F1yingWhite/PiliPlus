import 'dart:convert';

import 'package:PiliPlus/pages/video/pay_coins/view.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/backward_seek.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/forward_seek.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _InMemoryBox extends Fake implements Box<dynamic> {
  final Map<dynamic, dynamic> _data = <dynamic, dynamic>{};

  @override
  bool get isOpen => true;

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) {
    return _data.containsKey(key) ? _data[key] : defaultValue;
  }

  @override
  bool containsKey(dynamic key) => _data.containsKey(key);

  @override
  Future<void> put(dynamic key, dynamic value) {
    _data[key] = value;
    return Future<void>.value();
  }

  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) {
    _data.addAll(entries);
    return Future<void>.value();
  }

  @override
  Future<void> delete(dynamic key) {
    _data.remove(key);
    return Future<void>.value();
  }

  @override
  Future<int> clear() {
    final removed = _data.length;
    _data.clear();
    return Future<int>.value(removed);
  }
}

/// Minimal valid 1x1 transparent PNG bytes so `Image.asset` decodes cleanly
/// in headless widget tests regardless of working directory.
final Uint8List _kTransparent1x1Png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FakeImageAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object?>{})!;
    }
    if (key == 'AssetManifest.json') {
      return ByteData.sublistView(utf8.encode('{}'));
    }
    return ByteData.sublistView(_kTransparent1x1Png);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GStorage.setting = _InMemoryBox();
    GStorage.localCache = _InMemoryBox();
    GStorage.video = _InMemoryBox();
  });

  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.setting.put(SettingBoxKey.coinWithLike, true);
    GlobalData().coins = 10;
  });

  tearDown(Get.reset);

  group('BackwardSeekIndicator', () {
    testWidgets(
      'mounts with 160ms easeOutCubic/easeInCubic animation, frosted pill surface, and tabular figures',
      (tester) async {
        Duration? submitted;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 240,
                height: 240,
                child: BackwardSeekIndicator(
                  duration: const Duration(seconds: 10),
                  onSubmitted: (d) => submitted = d,
                ),
              ),
            ),
          ),
        );

        expect(find.byIcon(Icons.fast_rewind_rounded), findsOneWidget);
        final textWidget = tester.widget<Text>(find.text('快退10秒'));
        expect(
          textWidget.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );

        // Verify 160ms animation curve & scale alignment.
        final fade = tester.widget<FadeTransition>(
          find.descendant(
            of: find.byType(BackwardSeekIndicator),
            matching: find.byType(FadeTransition),
          ),
        );
        final curved = fade.opacity as CurvedAnimation;
        expect(curved.curve, Curves.easeOutCubic);
        expect(curved.reverseCurve, Curves.easeInCubic);
        final controller = curved.parent as AnimationController;
        expect(controller.duration, const Duration(milliseconds: 160));
        expect(controller.reverseDuration, const Duration(milliseconds: 160));

        final scale = tester.widget<ScaleTransition>(
          find.descendant(
            of: find.byType(BackwardSeekIndicator),
            matching: find.byType(ScaleTransition),
          ),
        );
        expect(scale.alignment, Alignment.centerLeft);
        expect(scale.scale.value, closeTo(0.90, 0.01));

        // Pump 160ms forward animation to settle fully visible.
        await tester.pump(const Duration(milliseconds: 160));
        expect(fade.opacity.value, closeTo(1.0, 0.001));
        expect(scale.scale.value, closeTo(1.0, 0.001));

        // Verify frosted charcoal pill surface (0xCC141416 + 0x24FFFFFF rim).
        final containers = tester.widgetList<Container>(
          find.descendant(
            of: find.byType(BackwardSeekIndicator),
            matching: find.byType(Container),
          ),
        );
        final pill = containers.firstWhere(
          (c) =>
              c.decoration is BoxDecoration &&
              (c.decoration! as BoxDecoration).color == const Color(0xCC141416),
        );
        final pillDeco = pill.decoration! as BoxDecoration;
        expect(pillDeco.color, const Color(0xCC141416));
        expect(
          pillDeco.border,
          Border.all(color: const Color(0x24FFFFFF), width: 0.8),
        );
        expect(
          pillDeco.borderRadius,
          const BorderRadius.all(Radius.circular(20)),
        );

        // Tap twice to verify accumulating seconds and resetting dismiss timer.
        await tester.tap(find.byType(InkWell));
        await tester.pump();
        expect(find.text('快退20秒'), findsOneWidget);

        await tester.tap(find.byType(InkWell));
        await tester.pump();
        expect(find.text('快退30秒'), findsOneWidget);
        expect(submitted, isNull);

        // Wait 450ms hold + 160ms reverse animation for submission.
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(submitted, const Duration(seconds: 30));
      },
    );

    testWidgets(
      'disposes cleanly before dismiss timer fires without timer leaks',
      (tester) async {
        Duration? submitted;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 240,
                height: 240,
                child: BackwardSeekIndicator(
                  duration: const Duration(seconds: 10),
                  onSubmitted: (d) => submitted = d,
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 80));
        await tester.tap(find.byType(InkWell));
        await tester.pump();
        expect(find.text('快退20秒'), findsOneWidget);

        // Unmount before the 450ms timer completes.
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pump(const Duration(seconds: 1));

        expect(submitted, isNull);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('ForwardSeekIndicator', () {
    testWidgets(
      'mounts with 160ms easeOutCubic/easeInCubic animation, frosted pill surface, and tabular figures',
      (tester) async {
        Duration? submitted;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 240,
                height: 240,
                child: ForwardSeekIndicator(
                  duration: const Duration(seconds: 10),
                  onSubmitted: (d) => submitted = d,
                ),
              ),
            ),
          ),
        );

        expect(find.byIcon(Icons.fast_forward_rounded), findsOneWidget);
        final textWidget = tester.widget<Text>(find.text('快进10秒'));
        expect(
          textWidget.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );

        // Verify 160ms animation curve & scale alignment.
        final fade = tester.widget<FadeTransition>(
          find.descendant(
            of: find.byType(ForwardSeekIndicator),
            matching: find.byType(FadeTransition),
          ),
        );
        final curved = fade.opacity as CurvedAnimation;
        expect(curved.curve, Curves.easeOutCubic);
        expect(curved.reverseCurve, Curves.easeInCubic);
        final controller = curved.parent as AnimationController;
        expect(controller.duration, const Duration(milliseconds: 160));
        expect(controller.reverseDuration, const Duration(milliseconds: 160));

        final scale = tester.widget<ScaleTransition>(
          find.descendant(
            of: find.byType(ForwardSeekIndicator),
            matching: find.byType(ScaleTransition),
          ),
        );
        expect(scale.alignment, Alignment.centerRight);
        expect(scale.scale.value, closeTo(0.90, 0.01));

        await tester.pump(const Duration(milliseconds: 160));
        expect(fade.opacity.value, closeTo(1.0, 0.001));
        expect(scale.scale.value, closeTo(1.0, 0.001));

        // Verify frosted charcoal pill surface (0xCC141416 + 0x24FFFFFF rim).
        final containers = tester.widgetList<Container>(
          find.descendant(
            of: find.byType(ForwardSeekIndicator),
            matching: find.byType(Container),
          ),
        );
        final pill = containers.firstWhere(
          (c) =>
              c.decoration is BoxDecoration &&
              (c.decoration! as BoxDecoration).color == const Color(0xCC141416),
        );
        final pillDeco = pill.decoration! as BoxDecoration;
        expect(pillDeco.color, const Color(0xCC141416));
        expect(
          pillDeco.border,
          Border.all(color: const Color(0x24FFFFFF), width: 0.8),
        );
        expect(
          pillDeco.borderRadius,
          const BorderRadius.all(Radius.circular(20)),
        );

        // Repeated taps accumulate seconds.
        await tester.tap(find.byType(InkWell));
        await tester.pump();
        expect(find.text('快进20秒'), findsOneWidget);

        await tester.tap(find.byType(InkWell));
        await tester.pump();
        expect(find.text('快进30秒'), findsOneWidget);
        expect(submitted, isNull);

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(submitted, const Duration(seconds: 30));
      },
    );

    testWidgets(
      'disposes cleanly before dismiss timer fires without timer leaks',
      (tester) async {
        Duration? submitted;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 240,
                height: 240,
                child: ForwardSeekIndicator(
                  duration: const Duration(seconds: 10),
                  onSubmitted: (d) => submitted = d,
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 80));
        await tester.tap(find.byType(InkWell));
        await tester.pump();
        expect(find.text('快进20秒'), findsOneWidget);

        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pump(const Duration(seconds: 1));

        expect(submitted, isNull);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('PayCoinsPage ValueNotifier lifecycle', () {
    testWidgets(
      'mounts, toggles _coinWithLike via ValueListenableBuilder, and unmounts cleanly',
      (tester) async {
        final bundle = _FakeImageAssetBundle();

        await tester.pumpWidget(
          DefaultAssetBundle(
            bundle: bundle,
            child: MaterialApp(
              home: Scaffold(
                body: PayCoinsPage(
                  onPayCoin: (_, _) {},
                  hasCoin: false,
                  hasCopyright: true,
                ),
              ),
            ),
          ),
        );

        // Settle the initial post-frame _scale22Controller bounce.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(find.text(' 同时点赞'), findsOneWidget);
        expect(find.byIcon(Icons.check_box_outlined), findsOneWidget);
        expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
        expect(
          find.descendant(
            of: find.byType(PayCoinsPage),
            matching: find.byType(ValueListenableBuilder<bool>),
          ),
          findsOneWidget,
        );

        // Toggle off -> checkbox becomes unchecked and preference updates.
        await tester.tap(find.text(' 同时点赞'));
        await tester.pump();
        expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
        expect(find.byIcon(Icons.check_box_outlined), findsNothing);
        expect(GStorage.setting.get(SettingBoxKey.coinWithLike), isFalse);

        // Toggle back on -> checkbox returns to checked and preference updates.
        await tester.tap(find.text(' 同时点赞'));
        await tester.pump();
        expect(find.byIcon(Icons.check_box_outlined), findsOneWidget);
        expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
        expect(GStorage.setting.get(SettingBoxKey.coinWithLike), isTrue);

        // Unmount cleanly: zero GetX GetStream or ValueNotifier disposal errors.
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'unmounts cleanly mid-animation with hasCopyright: false',
      (tester) async {
        final bundle = _FakeImageAssetBundle();

        await tester.pumpWidget(
          DefaultAssetBundle(
            bundle: bundle,
            child: MaterialApp(
              home: Scaffold(
                body: PayCoinsPage(
                  onPayCoin: (_, _) {},
                  hasCoin: true,
                  hasCopyright: false,
                ),
              ),
            ),
          ),
        );

        // Unmount immediately while post-frame _scale animation is in flight.
        await tester.pump(const Duration(milliseconds: 25));
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
