import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const appBarKey = ValueKey<String>('appBar');
  const playerKey = ValueKey<String>('player');
  const bodyKey = ValueKey<String>('body');
  const introKey = ValueKey<String>('intro');

  Future<void> pumpVideoLayout(
    WidgetTester tester, {
    required Size viewport,
    required VideoLayoutType layoutType,
    EdgeInsets padding = EdgeInsets.zero,
    bool isPortrait = false,
    bool isFullScreen = false,
    bool includeAppBar = true,
    bool? includeIntro,
  }) async {
    final hasIntro =
        includeIntro ??
        (layoutType == VideoLayoutType.HLV ||
            layoutType == VideoLayoutType.HLH);
    tester.view.physicalSize = const Size(2000, 1400);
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
            child: VideoLayout(
              layoutType: layoutType,
              padding: padding,
              isPortrait: isPortrait,
              isFullScreen: isFullScreen,
              appBar: includeAppBar
                  ? const SizedBox.expand(key: appBarKey)
                  : null,
              player: const SizedBox.expand(key: playerKey),
              body: const SizedBox.expand(key: bodyKey),
              intro: hasIntro ? const SizedBox.expand(key: introKey) : null,
            ),
          ),
        ),
      ),
    );
  }

  group('VideoLayout .HLV mode', () {
    testWidgets(
      'positions intro, player, and body cleanly without overlap or double-padding under HarmonyOS punch-hole insets',
      (tester) async {
        const viewport = Size(1200, 600);
        const padding = EdgeInsets.fromLTRB(56, 32, 56, 20);

        await pumpVideoLayout(
          tester,
          viewport: viewport,
          layoutType: VideoLayoutType.HLV,
          padding: padding,
        );

        expect(tester.takeException(), isNull);

        final appBarRect = tester.getRect(find.byKey(appBarKey));
        final introRect = tester.getRect(find.byKey(introKey));
        final playerRect = tester.getRect(find.byKey(playerKey));
        final bodyRect = tester.getRect(find.byKey(bodyKey));

        expect(appBarRect, const Rect.fromLTWH(0, 0, 1200, 32));

        const expectedPlayerHeight = 600.0 - 32.0 - 20.0;
        const expectedPlayerWidth =
            expectedPlayerHeight / Style.aspectRatio16x9;
        const expectedBodyWidth =
            (1200.0 - expectedPlayerWidth - 112.0) / 2.0;

        expect(playerRect.width, closeTo(expectedPlayerWidth, 0.01));
        expect(playerRect.height, closeTo(expectedPlayerHeight, 0.01));
        expect(
          playerRect.left,
          closeTo((1200.0 - expectedPlayerWidth) / 2.0, 0.01),
        );
        expect(playerRect.top, 32.0);

        // intro sits inside left punch-hole padding up to player.left.
        expect(introRect.left, padding.left);
        expect(introRect.top, 32.0);
        expect(introRect.width, closeTo(expectedBodyWidth, 0.01));
        expect(introRect.height, 600.0 - 32.0);
        expect(introRect.right, closeTo(playerRect.left, 0.01));

        // body sits from player.right to viewport.width - padding.right (no double-padding).
        expect(bodyRect.left, closeTo(playerRect.right, 0.01));
        expect(bodyRect.top, 32.0);
        expect(bodyRect.width, closeTo(expectedBodyWidth, 0.01));
        expect(bodyRect.height, 600.0 - 32.0);
        expect(bodyRect.right, closeTo(viewport.width - padding.right, 0.01));
      },
    );

    testWidgets(
      'clamps bodyWidth to 0 without negative-width crash when punch-hole padding is huge',
      (tester) async {
        const viewport = Size(500, 600);
        const padding = EdgeInsets.fromLTRB(180, 32, 180, 20);

        await pumpVideoLayout(
          tester,
          viewport: viewport,
          layoutType: VideoLayoutType.HLV,
          padding: padding,
        );

        expect(tester.takeException(), isNull);
        final introSize = tester.getSize(find.byKey(introKey));
        final bodySize = tester.getSize(find.byKey(bodyKey));
        final playerSize = tester.getSize(find.byKey(playerKey));

        expect(introSize.width, 0.0);
        expect(bodySize.width, 0.0);
        expect(playerSize.width, greaterThan(0.0));
        expect(playerSize.height, greaterThan(0.0));
      },
    );
  });

  group('VideoLayout .HS mode (unfolded HarmonyOS foldable)', () {
    testWidgets(
      'clamps playerHeight cleanly between 0.35*H and 0.55*H (~W/(16/9)) on 1100x1150 square foldable',
      (tester) async {
        const viewport = Size(1100, 1150);
        const padding = EdgeInsets.fromLTRB(0, 36, 0, 24);

        expect(
          defineVideoLayoutType(
            BoxConstraints.tight(viewport),
            horizontalScreen: true,
            isVertical: false,
          ),
          VideoLayoutType.HS,
        );

        await pumpVideoLayout(
          tester,
          viewport: viewport,
          layoutType: VideoLayoutType.HS,
          padding: padding,
          includeIntro: false,
        );

        expect(tester.takeException(), isNull);

        final playerRect = tester.getRect(find.byKey(playerKey));
        final bodyRect = tester.getRect(find.byKey(bodyKey));

        const expected16x9Height = 1100.0 / Style.aspectRatio16x9; // 618.75
        expect(playerRect.width, 1100.0);
        expect(playerRect.height, closeTo(expected16x9Height, 0.01));
        expect(playerRect.height, greaterThanOrEqualTo(1150.0 * 0.35));
        expect(playerRect.height, lessThanOrEqualTo(1150.0 * 0.55));
        // Significantly larger than the legacy H / 2.5 (= 460.0) layout.
        expect(playerRect.height, greaterThan(1150.0 / 2.5));

        expect(bodyRect.top, closeTo(36.0 + expected16x9Height, 0.01));
        expect(
          bodyRect.height,
          closeTo(1150.0 - expected16x9Height - 36.0, 0.01),
        );
        expect(bodyRect.width, 1100.0);
      },
    );

    testWidgets(
      'enforces upper 0.55*H and lower 0.35*H clamps for .HS',
      (tester) async {
        // Wide aspect: W / (16/9) = 675 > 0.55 * 900 = 495 -> clamped to 495.
        await pumpVideoLayout(
          tester,
          viewport: const Size(1200, 900),
          layoutType: VideoLayoutType.HS,
          includeIntro: false,
        );
        expect(tester.getSize(find.byKey(playerKey)).height, closeTo(495.0, 0.01));

        // Tall aspect: W / (16/9) = 281.25 < 0.35 * 1000 = 350 -> clamped to 350.
        await pumpVideoLayout(
          tester,
          viewport: const Size(500, 1000),
          layoutType: VideoLayoutType.HS,
          includeIntro: false,
        );
        expect(tester.getSize(find.byKey(playerKey)).height, closeTo(350.0, 0.01));
      },
    );
  });

  group('VideoLayout .HLH, .SH, and .SV modes', () {
    testWidgets('.HLH lays out player, intro below player, and body on right', (
      tester,
    ) async {
      const viewport = Size(1280, 800);
      const padding = EdgeInsets.fromLTRB(48, 28, 32, 16);

      await pumpVideoLayout(
        tester,
        viewport: viewport,
        layoutType: VideoLayoutType.HLH,
        padding: padding,
      );

      expect(tester.takeException(), isNull);

      final playerRect = tester.getRect(find.byKey(playerKey));
      final introRect = tester.getRect(find.byKey(introKey));
      final bodyRect = tester.getRect(find.byKey(bodyKey));

      expect(playerRect.left, 48.0);
      expect(playerRect.top, 28.0);
      expect(playerRect.width, closeTo(816.0, 0.01));
      expect(playerRect.height, closeTo(816.0 / Style.aspectRatio16x9, 0.01));

      expect(introRect.left, 48.0);
      expect(introRect.top, closeTo(playerRect.bottom, 0.01));
      expect(introRect.width, closeTo(playerRect.width, 0.01));
      expect(introRect.bottom, closeTo(800.0, 0.01));

      expect(bodyRect.left, closeTo(playerRect.right, 0.01));
      expect(bodyRect.top, 28.0);
      expect(bodyRect.right, closeTo(1280.0 - 32.0, 0.01));
      expect(bodyRect.bottom, closeTo(800.0, 0.01));
    });

    testWidgets('.SH lays out wide player on left and body on right', (
      tester,
    ) async {
      const viewport = Size(1600, 600);
      const padding = EdgeInsets.fromLTRB(40, 24, 32, 20);

      await pumpVideoLayout(
        tester,
        viewport: viewport,
        layoutType: VideoLayoutType.SH,
        padding: padding,
        includeIntro: false,
      );

      expect(tester.takeException(), isNull);

      final playerRect = tester.getRect(find.byKey(playerKey));
      final bodyRect = tester.getRect(find.byKey(bodyKey));

      const expectedPlayerH = 600.0 - 24.0 - 20.0;
      const expectedPlayerW = expectedPlayerH * Style.aspectRatio16x9;

      expect(playerRect.left, 40.0);
      expect(playerRect.top, 24.0);
      expect(playerRect.width, closeTo(expectedPlayerW, 0.01));
      expect(playerRect.height, closeTo(expectedPlayerH, 0.01));

      expect(bodyRect.left, closeTo(40.0 + expectedPlayerW, 0.01));
      expect(bodyRect.top, 24.0);
      expect(bodyRect.right, closeTo(1600.0 - 32.0, 0.01));
      expect(bodyRect.height, closeTo(600.0 - 24.0, 0.01));
    });

    testWidgets('.SV lays out vertical player on left and body on right', (
      tester,
    ) async {
      const viewport = Size(900, 1000);
      const padding = EdgeInsets.fromLTRB(20, 32, 24, 24);

      await pumpVideoLayout(
        tester,
        viewport: viewport,
        layoutType: VideoLayoutType.SV,
        padding: padding,
        includeIntro: false,
      );

      expect(tester.takeException(), isNull);

      final playerRect = tester.getRect(find.byKey(playerKey));
      final bodyRect = tester.getRect(find.byKey(bodyKey));

      const expectedPlayerH = 1000.0 - 32.0 - 24.0;
      const expectedPlayerW = expectedPlayerH / Style.aspectRatio16x9;

      expect(playerRect.left, 20.0);
      expect(playerRect.top, 32.0);
      expect(playerRect.width, closeTo(expectedPlayerW, 0.01));
      expect(playerRect.height, closeTo(expectedPlayerH, 0.01));

      expect(bodyRect.left, closeTo(20.0 + expectedPlayerW, 0.01));
      expect(bodyRect.top, 32.0);
      expect(bodyRect.right, closeTo(900.0 - 24.0, 0.01));
      expect(bodyRect.height, closeTo(1000.0 - 32.0, 0.01));
    });
  });

  group('VideoLayout fullscreen & extreme constraints', () {
    for (final mode in const <VideoLayoutType>[
      VideoLayoutType.HLV,
      VideoLayoutType.HLH,
      VideoLayoutType.HS,
      VideoLayoutType.SH,
      VideoLayoutType.SV,
    ]) {
      testWidgets(
        '$mode fills viewport cleanly in fullscreen mode',
        (tester) async {
          const viewport = Size(1000, 600);
          await pumpVideoLayout(
            tester,
            viewport: viewport,
            layoutType: mode,
            padding: const EdgeInsets.all(40),
            isFullScreen: true,
          );

          expect(tester.takeException(), isNull);
          expect(
            tester.getRect(find.byKey(appBarKey)),
            const Rect.fromLTWH(0, 0, 1000, 0),
          );
          expect(
            tester.getRect(find.byKey(playerKey)),
            const Rect.fromLTWH(0, 0, 1000, 600),
          );
        },
      );

      testWidgets(
        '$mode handles narrow viewport and oversized padding without negative Size crash',
        (tester) async {
          for (final viewport in const <Size>[Size(120, 80), Size.zero]) {
            await pumpVideoLayout(
              tester,
              viewport: viewport,
              layoutType: mode,
              padding: const EdgeInsets.fromLTRB(200, 150, 200, 150),
            );

            expect(tester.takeException(), isNull);
            final playerSize = tester.getSize(find.byKey(playerKey));
            final bodySize = tester.getSize(find.byKey(bodyKey));
            expect(playerSize.width, greaterThanOrEqualTo(0.0));
            expect(playerSize.height, greaterThanOrEqualTo(0.0));
            expect(playerSize.isFinite, isTrue);
            expect(bodySize.width, greaterThanOrEqualTo(0.0));
            expect(bodySize.height, greaterThanOrEqualTo(0.0));
            expect(bodySize.isFinite, isTrue);
          }
        },
      );
    }
  });
}
