import 'dart:io';

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/image/opus_gallery_layout.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/theme/theme_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-ac2-storage-pref-image-test-',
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
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Pref corrupted and mismatched Hive value resilience', () {
    test(
      'coerces whole-number int values cleanly to double for double preference keys',
      () async {
        for (final intValue in const <int>[1, 2]) {
          await GStorage.setting.put(SettingBoxKey.danmakuOpacity, intValue);
          await GStorage.video.put(VideoBoxKey.playSpeedDefault, intValue);
          await GStorage.setting.put(SettingBoxKey.bufferSize, intValue);

          final opacity = Pref.danmakuOpacity;
          final playSpeed = Pref.playSpeedDefault;
          final bufferSize = Pref.bufferSize;

          expect(opacity, isA<double>());
          expect(opacity, intValue.toDouble());

          expect(playSpeed, isA<double>());
          expect(playSpeed, intValue.toDouble());

          expect(bufferSize, isA<double>());
          expect(bufferSize, intValue.toDouble());
        }

        // Non-numeric corrupted values fall back cleanly to defaults.
        await GStorage.setting.put(SettingBoxKey.danmakuOpacity, 'bad');
        await GStorage.video.put(VideoBoxKey.playSpeedDefault, 'bad');
        await GStorage.setting.put(SettingBoxKey.bufferSize, true);

        expect(Pref.danmakuOpacity, 1.0);
        expect(Pref.playSpeedDefault, 1.0);
        expect(Pref.bufferSize, 4.0);
      },
    );

    test(
      'falls back cleanly to valid enum defaults for out-of-bounds ints and wrong types',
      () async {
        for (final badValue in const <Object>[-1, 999, 'bad']) {
          await GStorage.setting.put(SettingBoxKey.themeMode, badValue);
          await GStorage.setting.put(SettingBoxKey.fullScreenMode, badValue);
          await GStorage.setting.put(SettingBoxKey.replySortType, badValue);
          await GStorage.video.put(VideoBoxKey.playRepeat, badValue);
          await GStorage.setting.put(SettingBoxKey.horizontalScreen, false);

          expect(Pref.themeType, ThemeType.system);
          expect(Pref.themeMode, ThemeMode.system);
          expect(Pref.fullScreenMode, FullScreenMode.auto);
          expect(Pref.replySortType, ReplySortType.hot);
          expect(Pref.playRepeat, PlayRepeat.pause);
        }
      },
    );

    test(
      'handles malformed windowSize, blockColor, and localCache values without crashing',
      () async {
        for (final badWindowSize in const <Object>[
          <int>[100],
          'bad',
          <Object>['not-a-num', 200],
          12345,
        ]) {
          await GStorage.setting.put(SettingBoxKey.windowSize, badWindowSize);
          expect(Pref.windowSize, const Size(1180.0, 720.0));
        }

        // Valid integer list coerces cleanly to Size.
        await GStorage.setting.put(SettingBoxKey.windowSize, <int>[1280, 720]);
        expect(Pref.windowSize, const Size(1280.0, 720.0));

        final defaultColors = SegmentType.values.map((e) => e.color).toList();
        for (final badBlockColor in <Object>[
          12345,
          'bad',
          const <String>['FF0000'],
        ]) {
          await GStorage.setting.put(SettingBoxKey.blockColor, badBlockColor);
          expect(Pref.blockColor, defaultColors);
        }

        // List with matching length but non-string/invalid entries falls back per item.
        await GStorage.setting.put(
          SettingBoxKey.blockColor,
          List<Object?>.filled(SegmentType.values.length, 12345),
        );
        expect(Pref.blockColor, defaultColors);

        // Corrupted localCache entries fall back cleanly.
        await GStorage.localCache.put(LocalCacheKey.historyPause, 'bad');
        await GStorage.localCache.put(LocalCacheKey.blackMids, 'not-a-set');
        expect(Pref.historyPause, isFalse);
        expect(Pref.blackMids, isEmpty);

        await GStorage.localCache.put(
          LocalCacheKey.blackMids,
          <Object>[101, 'bad', 202],
        );
        expect(Pref.blackMids, <int>{101, 202});
      },
    );
  });

  group('GStorage.importAllSettings non-destructive malformed JSON guard', () {
    test(
      'rejects non-map JSON payloads without wiping existing setting or video entries',
      () async {
        await GStorage.setting.put(SettingBoxKey.customColor, 42);
        await GStorage.video.put(VideoBoxKey.playSpeedDefault, 1.5);

        await expectLater(
          () => GStorage.importAllSettings('[1, 2, 3]'),
          throwsFormatException,
        );
        expect(GStorage.setting.get(SettingBoxKey.customColor), 42);
        expect(GStorage.video.get(VideoBoxKey.playSpeedDefault), 1.5);

        await expectLater(
          () => GStorage.importAllSettings('{not valid json'),
          throwsFormatException,
        );
        expect(GStorage.setting.get(SettingBoxKey.customColor), 42);
        expect(GStorage.video.get(VideoBoxKey.playSpeedDefault), 1.5);
      },
    );

    test(
      'rejects payloads with no valid map section and preserves non-map sibling boxes',
      () async {
        await GStorage.setting.put(SettingBoxKey.customColor, 7);
        await GStorage.video.put(VideoBoxKey.playSpeedDefault, 2.0);

        await expectLater(
          () => GStorage.importAllSettings('{"setting": "not-a-map"}'),
          throwsA(isA<FormatException>()),
        );

        expect(GStorage.setting.get(SettingBoxKey.customColor), 7);
        expect(GStorage.video.get(VideoBoxKey.playSpeedDefault), 2.0);

        await GStorage.importAllSettings(
          '{"setting": {"customColor": 9}, "video": "not-a-map"}',
        );

        expect(GStorage.setting.get(SettingBoxKey.customColor), 9);
        expect(GStorage.video.get(VideoBoxKey.playSpeedDefault), 2.0);
      },
    );
  });

  group('ImageUtils.thumbnailUrl', () {
    test('returns empty string for null and empty input', () {
      GlobalData().imgQuality = 10;

      expect(ImageUtils.thumbnailUrl(null), '');
      expect(ImageUtils.thumbnailUrl(''), '');
      expect(ImageUtils.thumbnailUrl(null, quality: 50), '');
      expect(ImageUtils.thumbnailUrl('', quality: 50), '');
    });

    test('preserves signed URLs with query string unchanged', () {
      GlobalData().imgQuality = 10;
      const signedUrl = 'https://i0.hdslb.com/a.jpg?expires=123';

      expect(ImageUtils.thumbnailUrl(signedUrl), signedUrl);
      expect(ImageUtils.thumbnailUrl(signedUrl, quality: 50), signedUrl);
    });

    test('appends @...q.webp suffix to normal URLs', () {
      GlobalData().imgQuality = 10;
      const normalUrl = 'https://i0.hdslb.com/a.jpg';

      expect(
        ImageUtils.thumbnailUrl(normalUrl),
        'https://i0.hdslb.com/a.jpg@10q.webp',
      );
      expect(
        ImageUtils.thumbnailUrl(normalUrl, quality: 50),
        'https://i0.hdslb.com/a.jpg@50q.webp',
      );
    });
  });

  group('num.cacheSize', () {
    testWidgets(
      'returns null cleanly for NaN, infinities, zero, and negative values',
      (tester) async {
        late BuildContext capturedContext;

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 2.0),
            child: Builder(
              builder: (context) {
                capturedContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        expect(double.nan.cacheSize(capturedContext), isNull);
        expect(double.infinity.cacheSize(capturedContext), isNull);
        expect(double.negativeInfinity.cacheSize(capturedContext), isNull);
        expect(0.cacheSize(capturedContext), isNull);
        expect(0.0.cacheSize(capturedContext), isNull);
        expect((-10).cacheSize(capturedContext), isNull);
        expect((-10.5).cacheSize(capturedContext), isNull);

        expect(100.cacheSize(capturedContext), 200);
        expect(50.5.cacheSize(capturedContext), 101);
      },
    );
  });

  group('OpusGalleryLayout', () {
    testWidgets(
      'lays out cleanly with zero, negative, and non-finite dimensions without constraint errors',
      (tester) async {
        const double maxWidth = 320.0;
        const childKey = ValueKey<String>('opus-gallery-child');
        const expectedFallbackHeight = maxWidth / Style.aspectRatio16x9;

        for (final dims in const <(double, double)>[
          (0, 0),
          (0, 180),
          (320, 0),
          (-100, 200),
          (200, -50),
          (double.nan, 100),
          (100, double.nan),
          (double.infinity, 100),
          (100, double.infinity),
          (double.negativeInfinity, double.infinity),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: maxWidth,
                    child: OpusGalleryLayout(
                      width: dims.$1,
                      height: dims.$2,
                      child: const SizedBox.expand(key: childKey),
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(
            tester.takeException(),
            isNull,
            reason: 'Expected no layout exception for dims=$dims',
          );

          final childSize = tester.getSize(find.byKey(childKey));
          expect(childSize.width.isFinite, isTrue);
          expect(childSize.height.isFinite, isTrue);
          expect(childSize.width, closeTo(maxWidth, 1e-6));
          expect(childSize.height, closeTo(expectedFallbackHeight, 1e-6));
        }
      },
    );

    testWidgets(
      'lays out valid positive finite dimensions using bounded aspect ratio',
      (tester) async {
        const double maxWidth = 320.0;
        const childKey = ValueKey<String>('opus-gallery-valid-child');

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: maxWidth,
                  child: OpusGalleryLayout(
                    width: 160,
                    height: 90,
                    child: SizedBox.expand(key: childKey),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final childSize = tester.getSize(find.byKey(childKey));
        expect(childSize.width, closeTo(maxWidth, 1e-6));
        expect(childSize.height, closeTo(90.0, 1e-6));
      },
    );
  });
}
