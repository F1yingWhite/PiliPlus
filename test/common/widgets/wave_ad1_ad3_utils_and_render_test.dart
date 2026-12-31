import 'package:PiliPlus/common/widgets/sliver/trending_header.dart';
import 'package:PiliPlus/common/widgets/text_ellipsis/paragraph_ellipsis.dart';
import 'package:PiliPlus/common/widgets/text_ellipsis/text_ellipsis.dart';
import 'package:PiliPlus/common/widgets/text_more/paragraph_more.dart';
import 'package:PiliPlus/common/widgets/text_more/rich_text_more.dart';
import 'package:PiliPlus/common/widgets/text_more/text_more.dart';
import 'package:PiliPlus/pages/article/widgets/dyn_blocked_layout.dart';
import 'package:PiliPlus/pages/dynamics/widgets/author_panel_layout.dart';
import 'package:PiliPlus/pages/dynamics/widgets/vote_layout.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/subtitle_utils.dart';
import 'package:PiliPlus/utils/waterfall.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme,
    home: Scaffold(
      body: Center(child: child),
    ),
  );
}

SliverConstraints _sliverConstraints(double crossAxisExtent) {
  return SliverConstraints(
    axisDirection: AxisDirection.down,
    growthDirection: GrowthDirection.forward,
    userScrollDirection: ScrollDirection.idle,
    scrollOffset: 0.0,
    precedingScrollExtent: 0.0,
    overlap: 0.0,
    remainingPaintExtent: 600.0,
    crossAxisExtent: crossAxisExtent,
    crossAxisDirection: AxisDirection.right,
    viewportMainAxisExtent: 600.0,
    remainingCacheExtent: 600.0,
    cacheOrigin: 0.0,
  );
}

class _TrendingHeaderHarness extends StatefulWidget {
  const _TrendingHeaderHarness({
    required this.childHeight,
    required this.offset,
    required this.controller,
    required this.onRatio,
  });

  final double childHeight;
  final double offset;
  final ScrollController controller;
  final ValueChanged<double> onRatio;

  @override
  State<_TrendingHeaderHarness> createState() => _TrendingHeaderHarnessState();
}

class _TrendingHeaderHarnessState extends State<_TrendingHeaderHarness> {
  double _lastRatio = -1.0;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      controller: widget.controller,
      slivers: <Widget>[
        TrendingHeader(
          offset: widget.offset,
          onScrollRatioChanged: (ratio) {
            widget.onRatio(ratio);
            if (mounted) {
              setState(() => _lastRatio = ratio);
            }
          },
          child: SizedBox(
            height: widget.childHeight,
            child: Text('ratio:$_lastRatio'),
          ),
        ),
        const SliverToBoxAdapter(
          child: SizedBox(height: 1200),
        ),
      ],
    );
  }
}

void main() {
  group('SubtitleUtils', () {
    test(
      'json2Vtt and json2Srt round 59.9999 cleanly without 60s or 1000ms overflow',
      () {
        final entries = <Map<String, Object>>[
          {'from': 59.9999, 'to': 60.0, 'content': 'Minute boundary'},
          {'from': 3599.9999, 'to': 3600.0, 'content': 'Hour boundary'},
        ];

        final vtt = SubtitleUtils.json2Vtt(entries);
        expect(
          vtt,
          'WEBVTT\n\n'
          '00:01:00.000 --> 00:01:00.000\n'
          'Minute boundary\n\n'
          '01:00:00.000 --> 01:00:00.000\n'
          'Hour boundary',
        );
        expect(vtt, isNot(contains('00:00:60')));
        expect(vtt, isNot(contains('.1000')));

        final srt = SubtitleUtils.json2Srt(entries);
        expect(
          srt,
          '1\n'
          '00:01:00,000 --> 00:01:00,000\n'
          'Minute boundary\n\n'
          '2\n'
          '01:00:00,000 --> 01:00:00,000\n'
          'Hour boundary',
        );
        expect(srt, isNot(contains('00:00:60')));
        expect(srt, isNot(contains(',1000')));
      },
    );

    test('negative and non-finite timestamps clamp to 00:00:00.000 / ,000', () {
      final entries = <Map<String, Object>>[
        {'from': -10.5, 'to': -0.001, 'content': 'neg'},
        {'from': double.nan, 'to': double.infinity, 'content': 'non-finite'},
        {'from': double.negativeInfinity, 'to': 1.25, 'content': 'neg-inf'},
      ];

      final vtt = SubtitleUtils.json2Vtt(entries);
      expect(
        vtt,
        'WEBVTT\n\n'
        '00:00:00.000 --> 00:00:00.000\n'
        'neg\n\n'
        '00:00:00.000 --> 00:00:00.000\n'
        'non-finite\n\n'
        '00:00:00.000 --> 00:00:01.250\n'
        'neg-inf',
      );

      final srt = SubtitleUtils.json2Srt(entries);
      expect(
        srt,
        '1\n'
        '00:00:00,000 --> 00:00:00,000\n'
        'neg\n\n'
        '2\n'
        '00:00:00,000 --> 00:00:00,000\n'
        'non-finite\n\n'
        '3\n'
        '00:00:00,000 --> 00:00:01,250\n'
        'neg-inf',
      );
    });

    test('malformed entries are skipped or handled cleanly without crashing', () {
      final list = <Object?>[
        null,
        123,
        'not-a-map',
        {'from': 'bad', 'to': 2, 'content': 'skip1'},
        {'from': 1, 'to': 'bad', 'content': 'skip2'},
        {'from': null, 'to': 2, 'content': 'skip3'},
        {'from': 1, 'to': 2, 'content': null},
        {'from': 2.5, 'to': 4.0, 'content': '  valid line  '},
      ];

      final vtt = SubtitleUtils.json2Vtt(list);
      expect(
        vtt,
        'WEBVTT\n\n'
        '00:00:01.000 --> 00:00:02.000\n'
        '\n\n'
        '00:00:02.500 --> 00:00:04.000\n'
        'valid line',
      );

      final srt = SubtitleUtils.json2Srt(list);
      expect(
        srt,
        '1\n'
        '00:00:01,000 --> 00:00:02,000\n'
        '\n\n'
        '2\n'
        '00:00:02,500 --> 00:00:04,000\n'
        'valid line',
      );
    });
  });

  group('StringExt', () {
    test('substring1 handles empty and short strings without RangeError', () {
      expect(''.substring1, '');
      expect('a'.substring1, 'a');
      expect('ab'.substring1, '');
      expect('abc'.substring1, 'b');
      expect('[doge]'.substring1, 'doge');
    });

    test('emote handles malformed bracket orders and normal emotes safely', () {
      expect(']a['.emote, ']a[');
      expect(']['.emote, '][');
      expect('[a]_[b'.emote, '[b');
      expect('[doge]'.emote, 'doge');
      expect('[tv_doge]'.emote, 'doge');
      expect('[pack|smile]'.emote, 'smile');
      expect(''.emote, '');
    });
  });

  group('SliverSimpleGridDelegateWithMaxCrossAxisExtent_', () {
    test(
      'returns at least 1 for zero/non-finite extent and invalidates cache on crossAxisSpacing change',
      () {
        final delegate = SliverSimpleGridDelegateWithMaxCrossAxisExtent_(
          maxCrossAxisExtent: 100.0,
        );

        expect(delegate.getCrossAxisCount(_sliverConstraints(0.0), 0.0), 1);
        expect(delegate.getCrossAxisCount(_sliverConstraints(0.0), 8.0), 1);
        expect(
          delegate.getCrossAxisCount(_sliverConstraints(double.infinity), 8.0),
          1,
        );

        // Same crossAxisExtent (220), varying crossAxisSpacing must invalidate cache.
        final c220 = _sliverConstraints(220.0);
        expect(delegate.getCrossAxisCount(c220, 0.0), 3);
        expect(delegate.crossAxisSpacing, 0.0);
        // Cached hit with same spacing.
        expect(delegate.getCrossAxisCount(c220, 0.0), 3);
        // Changed spacing: denom = 100 + 20 = 120 -> ceil(220 / 120) = 2.
        expect(delegate.getCrossAxisCount(c220, 20.0), 2);
        expect(delegate.crossAxisSpacing, 20.0);
        // Changed spacing again: denom = 100 + 150 = 250 -> ceil(220 / 250) = 1.
        expect(delegate.getCrossAxisCount(c220, 150.0), 1);
        expect(delegate.crossAxisSpacing, 150.0);

        // shouldRelayout resets cache only when maxCrossAxisExtent changes.
        final sameExtent = SliverSimpleGridDelegateWithMaxCrossAxisExtent_(
          maxCrossAxisExtent: 100.0,
        );
        expect(delegate.shouldRelayout(sameExtent), isFalse);
        expect(delegate.crossAxisCount, 1);

        final diffExtent = SliverSimpleGridDelegateWithMaxCrossAxisExtent_(
          maxCrossAxisExtent: 150.0,
        );
        expect(delegate.shouldRelayout(diffExtent), isTrue);
        expect(delegate.crossAxisCount, isNull);
        expect(delegate.crossAxisExtent, isNull);
        expect(delegate.crossAxisSpacing, isNull);
      },
    );
  });

  group('TextEllipsis & TextMore', () {
    testWidgets(
      'TextEllipsis paints cleanly after Light -> Dark theme color toggle (RenderComparison.paint)',
      (tester) async {
        // Blank second line before overflowing line 3 triggers _ellipsisPainter
        // (didExceedMaxLines && lineMetrics.lastOrNull?.width == 0.0).
        const text = 'First line\n\nThird overflowing line';

        Widget buildWithTheme(ThemeData theme, {double width = 200}) {
          return _app(
            SizedBox(
              width: width,
              child: const TextEllipsis(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            theme: theme,
          );
        }

        await tester.pumpWidget(buildWithTheme(ThemeData.light()));
        expect(tester.takeException(), isNull);

        final renderObj = tester.renderObject<RenderParagraphEllipsis>(
          find.byType(TextEllipsis),
        );
        expect(renderObj.hasSize, isTrue);
        final twoLineHeight = renderObj.size.height;
        expect(twoLineHeight, greaterThan(0));

        // Toggle Light -> Dark (changes DefaultTextStyle color -> RenderComparison.paint).
        await tester.pumpWidget(buildWithTheme(ThemeData.dark()));
        expect(tester.takeException(), isNull);

        // Toggle back Dark -> Light and also change textScaler.
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.light(),
            home: const Scaffold(
              body: Center(
                child: SizedBox(
                  width: 200,
                  child: TextEllipsis(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.linear(1.25),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);

        // Unmount cleanly so _ellipsisPainter is disposed without errors.
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'TextMore paints cleanly across Light -> Dark theme toggle, handles null text.style, and resolves overflow on resize',
      (tester) async {
        var showMoreTaps = 0;
        const longText =
            'One two three four five six seven eight nine ten eleven twelve.';

        Widget buildTextMore({
          required ThemeData theme,
          required double width,
          required Color primary,
        }) {
          return _app(
            SizedBox(
              width: width,
              child: TextMore(
                longText,
                maxLines: 2,
                primary: primary,
                onShowMore: () => showMoreTaps++,
              ),
            ),
            theme: theme,
          );
        }

        // Start narrow so it overflows and creates _morePainter.
        await tester.pumpWidget(
          buildTextMore(
            theme: ThemeData.light(),
            width: 120,
            primary: Colors.blue,
          ),
        );
        expect(tester.takeException(), isNull);

        final renderMore = tester.renderObject<RenderParagraphMore>(
          find.byType(TextMore),
        );
        expect(renderMore.didOverflowHeight, isTrue);
        final overflowHeight = renderMore.size.height;

        // Toggle Light -> Dark + update primary color (RenderComparison.paint).
        await tester.pumpWidget(
          buildTextMore(
            theme: ThemeData.dark(),
            width: 120,
            primary: Colors.pinkAccent,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(renderMore.didOverflowHeight, isTrue);

        // Tap on the "查看更多" area below textPainter.height.
        final rect = tester.getRect(find.byType(TextMore));
        await tester.tapAt(
          Offset(rect.left + 8, rect.bottom - 4),
        );
        await tester.pump();
        expect(showMoreTaps, 1);

        // Resize wide so overflow resolves (!didOverflowHeight).
        await tester.pumpWidget(
          buildTextMore(
            theme: ThemeData.dark(),
            width: 600,
            primary: Colors.pinkAccent,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(renderMore.didOverflowHeight, isFalse);
        expect(renderMore.size.height, lessThan(overflowHeight));

        // Resize narrow again to confirm re-creating _morePainter works cleanly.
        await tester.pumpWidget(
          buildTextMore(
            theme: ThemeData.light(),
            width: 120,
            primary: Colors.teal,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(renderMore.didOverflowHeight, isTrue);

        // Directly verify RichTextMore when text.style is literally null.
        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 100,
              child: RichTextMore(
                text: const TextSpan(
                  text: 'Line 1\nLine 2\nLine 3\nLine 4',
                ),
                maxLines: 2,
                primary: Colors.orange,
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final nullStyleRender = tester.renderObject<RenderParagraphMore>(
          find.byType(RichTextMore),
        );
        expect(nullStyleRender.text.style, isNull);
        expect(nullStyleRender.didOverflowHeight, isTrue);

        // Update primary color while text.style remains null.
        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 100,
              child: RichTextMore(
                text: const TextSpan(
                  text: 'Line 1\nLine 2\nLine 3\nLine 4',
                ),
                maxLines: 2,
                primary: Colors.purple,
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('TrendingHeader', () {
    testWidgets(
      'reports finite 0.0 once without NaN or infinite frame loop when scrollExtent == offset',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        final ratios = <double>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: _TrendingHeaderHarness(
                childHeight: 120.0,
                offset: 120.0,
                controller: controller,
                onRatio: ratios.add,
              ),
            ),
          ),
        );

        // pumpAndSettle verifies there is no infinite post-frame callback loop.
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(ratios, <double>[0.0]);
        expect(ratios.single.isFinite, isTrue);
        expect(ratios.single.isNaN, isFalse);

        // Also verify negative denominator (offset > scrollExtent) stays finite 0.0.
        ratios.clear();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: _TrendingHeaderHarness(
                childHeight: 80.0,
                offset: 140.0,
                controller: controller,
                onRatio: ratios.add,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(ratios.every((r) => r.isFinite && r == 0.0), isTrue);

        // Positive denominator (scrollExtent 220 - offset 120 = 100) tracks scroll ratio.
        ratios.clear();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: _TrendingHeaderHarness(
                childHeight: 220.0,
                offset: 120.0,
                controller: controller,
                onRatio: ratios.add,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        controller.jumpTo(50.0);
        await tester.pumpAndSettle();
        expect(ratios.last, closeTo(0.5, 0.001));

        controller.jumpTo(200.0);
        await tester.pumpAndSettle();
        expect(ratios.last, 1.0);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('DynBlockedLayout, AuthorLayout, VoteLayout', () {
    testWidgets(
      'DynBlockedLayout lays out cleanly under extreme constraints and uses buttonSize.height',
      (tester) async {
        for (final blockedType in const <int?>[0, 1, null]) {
          for (final size in const <Size>[
            Size(10, 10),
            Size.zero,
            Size(20, 5),
            Size(5, 100),
          ]) {
            await tester.pumpWidget(
              _app(
                SizedBox(
                  width: size.width,
                  height: size.height,
                  child: DynBlockedLayout(
                    blockedType: blockedType,
                    backgroundColor: Colors.grey,
                    background: const ColoredBox(color: Colors.black12),
                    icon: const SizedBox.expand(),
                    title: const Text('Title text'),
                    subtitle: const Text('Subtitle text'),
                    button: const SizedBox(width: 80, height: 32),
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull);
          }
        }

        // Verify default (blockedType: 0) height accounts for buttonSize.height
        // (80.0 + 24.0 padding = 104.0), NOT buttonSize.aspectRatio (1.25).
        await tester.pumpWidget(
          _app(
            const SizedBox(
              width: 300,
              child: DynBlockedLayout(
                blockedType: 0,
                backgroundColor: Colors.grey,
                background: ColoredBox(color: Colors.black12),
                icon: null,
                title: SizedBox(height: 16),
                subtitle: null,
                button: SizedBox(width: 100, height: 80),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(DynBlockedLayout)).height, 104.0);

        // Verify blockedType: 1 vertical centering accounts for buttonSize.height:
        // maxWidth = 200, height = 80 + 8 = 88, dy = (200 - 88)/2 + 8 = 64.
        const buttonKey = ValueKey<String>('blocked-type-1-btn');
        await tester.pumpWidget(
          _app(
            const SizedBox(
              width: 200,
              child: DynBlockedLayout(
                blockedType: 1,
                backgroundColor: Colors.grey,
                background: ColoredBox(color: Colors.black12),
                icon: null,
                title: null,
                subtitle: null,
                button: SizedBox(key: buttonKey, width: 100, height: 80),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final layoutTop = tester.getTopLeft(find.byType(DynBlockedLayout)).dy;
        final buttonTop = tester.getTopLeft(find.byKey(buttonKey)).dy;
        expect(buttonTop - layoutTop, closeTo(64.0, 0.01));
      },
    );

    testWidgets(
      'AuthorLayout lays out cleanly under extreme narrow/short and zero constraints',
      (tester) async {
        for (final size in const <Size>[
          Size(10, 10),
          Size.zero,
          Size(20, 5),
          Size(60, 40),
          Size(360, 40),
        ]) {
          await tester.pumpWidget(
            _app(
              SizedBox(
                width: size.width,
                height: size.height,
                child: AuthorLayout(
                  avatar: const ColoredBox(color: Colors.blue),
                  uname: const Text('Username'),
                  subtitle: const Text('10m ago'),
                  fanNum: const Text('000123'),
                  decorate: const SizedBox(width: 84, height: 32),
                  action: const SizedBox.square(dimension: 32),
                  toUserPage: () {},
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        }

        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'VoteLayout lays out cleanly under extreme tight/zero constraints and landscape width',
      (tester) async {
        for (final constraints in const <BoxConstraints>[
          BoxConstraints.tightFor(width: 10, height: 10),
          BoxConstraints.tightFor(width: 0, height: 0),
          BoxConstraints.tightFor(width: 20, height: 5),
          BoxConstraints(maxWidth: 10, maxHeight: 10),
          BoxConstraints(minWidth: 10, maxWidth: 100, minHeight: 10, maxHeight: 10),
          BoxConstraints(maxWidth: 800, maxHeight: 300),
        ]) {
          await tester.pumpWidget(
            _app(
              ConstrainedBox(
                constraints: constraints,
                child: const VoteLayout(
                  left: SizedBox(width: 200, height: 50),
                  right: SizedBox(width: 200, height: 50),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
