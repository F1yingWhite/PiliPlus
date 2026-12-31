import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero_dialog_route.dart';
import 'package:PiliPlus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/utils/theme_utils.dart' show ThemeExt;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _TestOwner extends BaseOwner {
  _TestOwner({required String name, int mid = 1}) {
    this.name = name;
    this.mid = mid;
  }
}

class _TestStat extends BaseStat {
  _TestStat({int view = 0, int danmu = 0, int like = 0}) {
    this.view = view;
    this.danmu = danmu;
    this.like = like;
  }
}

class _TestHorizontalVideo extends HorizontalVideoModel {
  _TestHorizontalVideo({
    required String title,
    int duration = 0,
    num? progress,
    String? badge,
    bool? isLive,
    int pubdate = 0,
    List<({bool isEm, String text})>? titleList,
    String ownerName = 'UP主',
    int view = 1200,
    int danmu = 45,
  }) {
    this.title = title;
    bvid = 'BV1xx411c7mD';
    cid = 10001;
    // Empty cover renders local placeholder without triggering network calls.
    cover = '';
    this.duration = duration;
    this.progress = progress;
    this.badge = badge;
    this.isLive = isLive;
    this.pubdate = pubdate;
    this.titleList = titleList;
    owner = _TestOwner(name: ownerName);
    stat = _TestStat(view: view, danmu: danmu);
  }
}

Widget _app(
  Widget child, {
  Brightness brightness = Brightness.light,
}) {
  return MaterialApp(
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.pink,
        brightness: brightness,
      ),
      extensions: const [ThemeExt()],
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  group('PBadge', () {
    testWidgets('returns SizedBox.shrink when text is null or empty', (
      tester,
    ) async {
      for (final text in const <String?>[null, '']) {
        await tester.pumpWidget(_app(PBadge(text: text, isStack: false)));
        expect(find.byType(SizedBox), findsOneWidget);
        expect(find.byType(Container), findsNothing);
        expect(find.byType(Text), findsNothing);
      }
    });

    testWidgets(
      'non-bordered badge types omit BoxDecoration.border and apply +1 padding compensation',
      (tester) async {
        for (final brightness in Brightness.values) {
          for (final type in const <PBadgeType>[
            PBadgeType.primary,
            PBadgeType.secondary,
            PBadgeType.gray,
            PBadgeType.error,
            PBadgeType.free,
            PBadgeType.shop,
          ]) {
            await tester.pumpWidget(
              _app(
                PBadge(
                  text: type.name,
                  type: type,
                  isStack: false,
                ),
                brightness: brightness,
              ),
            );

            final container = tester.widget<Container>(find.byType(Container));
            final decoration = container.decoration! as BoxDecoration;
            expect(
              decoration.border,
              isNull,
              reason: '$type ($brightness) should not paint a transparent border',
            );
            expect(
              container.padding,
              const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
              reason: '$type ($brightness) should use compensated no-border padding',
            );
          }
        }

        // Custom padding on non-bordered badge gets +1 on each edge.
        await tester.pumpWidget(
          _app(
            const PBadge(
              text: 'CUSTOM',
              type: PBadgeType.primary,
              isStack: false,
              padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
            ),
          ),
        );
        final customContainer = tester.widget<Container>(find.byType(Container));
        expect(
          customContainer.padding,
          const EdgeInsets.symmetric(vertical: 5, horizontal: 7),
        );
      },
    );

    testWidgets(
      'line_primary and line_secondary render explicit border with transparent background and uncompensated padding',
      (tester) async {
        for (final type in const <PBadgeType>[
          PBadgeType.line_primary,
          PBadgeType.line_secondary,
        ]) {
          await tester.pumpWidget(
            _app(
              PBadge(
                text: type.name,
                type: type,
                isStack: false,
              ),
            ),
          );

          final container = tester.widget<Container>(find.byType(Container));
          final decoration = container.decoration! as BoxDecoration;
          expect(decoration.color, Colors.transparent);
          expect(decoration.border, isA<Border>());
          expect(
            container.padding,
            const EdgeInsets.symmetric(vertical: 2, horizontal: 3),
          );
        }

        // Custom padding on bordered badge is preserved verbatim.
        await tester.pumpWidget(
          _app(
            const PBadge(
              text: 'LINE',
              type: PBadgeType.line_primary,
              isStack: false,
              padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
            ),
          ),
        );
        final customBordered = tester.widget<Container>(find.byType(Container));
        expect(
          customBordered.padding,
          const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
        );
      },
    );

    testWidgets(
      'respects isStack positioning, PBadgeSize border radius, isBold, and textScaleFactor',
      (tester) async {
        await tester.pumpWidget(
          _app(
            const Stack(
              children: [
                PBadge(
                  text: 'HOT',
                  top: 6,
                  right: 8,
                  size: PBadgeSize.small,
                  isBold: false,
                  textScaleFactor: 1.25,
                ),
              ],
            ),
          ),
        );

        final positioned = tester.widget<Positioned>(find.byType(Positioned));
        expect(positioned.top, 6);
        expect(positioned.right, 8);
        expect(positioned.bottom, isNull);
        expect(positioned.left, isNull);

        final container = tester.widget<Container>(find.byType(Container));
        final decoration = container.decoration! as BoxDecoration;
        expect(decoration.borderRadius, const BorderRadius.all(Radius.circular(3)));

        final text = tester.widget<Text>(find.text('HOT'));
        expect(text.style?.fontWeight, isNull);
        expect(text.textScaler, const TextScaler.linear(1.25));

        // Medium size with isStack: false renders no Positioned and radius 4.
        await tester.pumpWidget(
          _app(
            const PBadge(
              text: 'MED',
              isStack: false,
              size: PBadgeSize.medium,
            ),
          ),
        );
        expect(find.byType(Positioned), findsNothing);
        final medContainer = tester.widget<Container>(find.byType(Container));
        final medDec = medContainer.decoration! as BoxDecoration;
        expect(medDec.borderRadius, const BorderRadius.all(Radius.circular(4)));
      },
    );
  });

  group('HeroDialogRoute', () {
    test('exposes expected non-opaque dialog route defaults', () {
      final route = HeroDialogRoute<void>(
        pageBuilder: (_, _, _) => const SizedBox.shrink(),
      );
      expect(route.opaque, isFalse);
      expect(route.barrierDismissible, isFalse);
      expect(route.barrierColor, isNull);
      expect(route.barrierLabel, isNull);
      expect(route.maintainState, isTrue);
      expect(route.transitionDuration, const Duration(milliseconds: 300));
    });

    testWidgets(
      'transitions with hoisted Curves.easeOutCubic FadeTransition on push and pop',
      (tester) async {
        final navKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navKey,
            home: const Scaffold(body: Text('Base')),
          ),
        );

        navKey.currentState!.push(
          HeroDialogRoute<void>(
            pageBuilder: (_, _, _) => const Center(
              child: Text('Overlay', key: ValueKey('overlay_text')),
            ),
          ),
        );

        // Frame 0: animation starts at 0.0.
        await tester.pump();
        final overlayFinder = find.byKey(
          const ValueKey('overlay_text'),
          skipOffstage: false,
        );
        expect(overlayFinder, findsOneWidget);

        FadeTransition findOverlayFade() => tester.widget<FadeTransition>(
          find
              .ancestor(
                of: overlayFinder,
                matching: find.byType(FadeTransition, skipOffstage: false),
              )
              .first,
        );

        expect(findOverlayFade().opacity.value, closeTo(0.0, 1e-6));

        // Midpoint (150ms of 300ms -> t = 0.5): Curves.easeOutCubic(0.5) == 0.875.
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          findOverlayFade().opacity.value,
          closeTo(Curves.easeOutCubic.transform(0.5), 1e-3),
        );

        // End of transition (300ms -> t = 1.0).
        await tester.pump(const Duration(milliseconds: 150));
        expect(findOverlayFade().opacity.value, closeTo(1.0, 1e-6));

        // Pop cleanly removes the overlay route.
        navKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(overlayFinder, findsNothing);
        expect(find.text('Base'), findsOneWidget);
      },
    );
  });

  group('VideoCardH', () {
    testWidgets(
      'guards zero and negative duration when progress is non-zero without NaN or Infinity',
      (tester) async {
        for (final duration in const <int>[0, -1]) {
          final item = _TestHorizontalVideo(
            title: 'Zero duration guard',
            duration: duration,
            progress: 42,
          );

          await tester.pumpWidget(
            _app(
              SizedBox(
                width: 400,
                height: 110,
                child: VideoCardH(videoItem: item),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          final indicator = tester.widget<VideoProgressIndicator>(
            find.byType(VideoProgressIndicator),
          );
          expect(indicator.progress, 0.0);
          expect(indicator.progress.isFinite, isTrue);
        }
      },
    );

    testWidgets(
      'renders completed (-1), clamped (> duration), partial progress, and duration-only states accurately',
      (tester) async {
        // Completed (-1): progress == 1.0 and '已看完' badge.
        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 400,
              height: 110,
              child: VideoCardH(
                videoItem: _TestHorizontalVideo(
                  title: 'Completed video',
                  duration: 120,
                  progress: -1,
                ),
              ),
            ),
          ),
        );
        expect(find.text('已看完'), findsOneWidget);
        expect(
          tester
              .widget<VideoProgressIndicator>(
                find.byType(VideoProgressIndicator),
              )
              .progress,
          1.0,
        );

        // Overflowing progress (> duration): clamped to 1.0.
        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 400,
              height: 110,
              child: VideoCardH(
                videoItem: _TestHorizontalVideo(
                  title: 'Overflow progress',
                  duration: 100,
                  progress: 250,
                ),
              ),
            ),
          ),
        );
        expect(
          tester
              .widget<VideoProgressIndicator>(
                find.byType(VideoProgressIndicator),
              )
              .progress,
          1.0,
        );

        // Partial progress: exact ratio 30 / 120 == 0.25 and formatted progress badge.
        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 400,
              height: 110,
              child: VideoCardH(
                videoItem: _TestHorizontalVideo(
                  title: 'Partial progress',
                  duration: 120,
                  progress: 30,
                ),
              ),
            ),
          ),
        );
        expect(find.text('00:30/02:00'), findsOneWidget);
        expect(
          tester
              .widget<VideoProgressIndicator>(
                find.byType(VideoProgressIndicator),
              )
              .progress,
          closeTo(0.25, 1e-6),
        );

        // Zero progress with positive duration: no progress bar, shows duration badge.
        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 400,
              height: 110,
              child: VideoCardH(
                videoItem: _TestHorizontalVideo(
                  title: 'Fresh video',
                  duration: 125,
                  progress: 0,
                ),
              ),
            ),
          ),
        );
        expect(find.byType(VideoProgressIndicator), findsNothing);
        expect(find.text('02:05'), findsOneWidget);
      },
    );

    testWidgets(
      'renders highlighted titleList, badge types, hides stats for live items, and fires onTap',
      (tester) async {
        var tapped = 0;
        final item = _TestHorizontalVideo(
          title: 'fallback',
          duration: 60,
          badge: '充电专属',
          isLive: false,
          ownerName: 'TesterUP',
          view: 25000,
          danmu: 300,
          titleList: const [
            (isEm: false, text: 'Flutter '),
            (isEm: true, text: 'HarmonyOS'),
          ],
        );

        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 400,
              height: 110,
              child: VideoCardH(
                videoItem: item,
                onTap: () => tapped++,
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('充电专属'), findsOneWidget);
        expect(find.text('TesterUP'), findsOneWidget);
        expect(find.byType(StatWidget), findsNWidgets(2));
        expect(find.text('2.5万'), findsOneWidget);
        expect(find.text('300'), findsOneWidget);

        final badge = tester.widget<PBadge>(
          find.ancestor(
            of: find.text('充电专属'),
            matching: find.byType(PBadge),
          ),
        );
        expect(badge.type, PBadgeType.error);

        await tester.tap(find.text('TesterUP'));
        await tester.pump();
        expect(tapped, 1);

        // Live card hides StatWidgets.
        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 400,
              height: 110,
              child: VideoCardH(
                videoItem: _TestHorizontalVideo(
                  title: 'Live stream',
                  isLive: true,
                  badge: '直播中',
                ),
              ),
            ),
          ),
        );
        expect(find.text('直播中'), findsOneWidget);
        expect(find.byType(StatWidget), findsNothing);
      },
    );
  });
}
