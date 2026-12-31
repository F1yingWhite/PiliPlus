import 'package:PiliPlus/common/widgets/managed_rich_text.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _TrackingTapGestureRecognizer extends TapGestureRecognizer {
  int disposeCount = 0;

  @override
  void dispose() {
    disposeCount++;
    super.dispose();
  }
}

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Center(child: child),
    ),
  );
}

void main() {
  group('disposeInlineSpanRecognizers', () {
    test('safely handles null span', () {
      expect(() => disposeInlineSpanRecognizers(null), returnsNormally);
    });

    test('disposes recognizers across nested TextSpans and skips WidgetSpan', () {
      final rootRecognizer = _TrackingTapGestureRecognizer();
      final childRecognizer = _TrackingTapGestureRecognizer();
      final nestedRecognizer = _TrackingTapGestureRecognizer();

      final span = TextSpan(
        text: 'root ',
        recognizer: rootRecognizer,
        children: <InlineSpan>[
          const WidgetSpan(child: SizedBox(width: 12, height: 12)),
          TextSpan(
            text: 'child ',
            recognizer: childRecognizer,
            children: <InlineSpan>[
              const TextSpan(text: 'plain '),
              TextSpan(
                text: 'nested',
                recognizer: nestedRecognizer,
              ),
              const WidgetSpan(child: Icon(Icons.star, size: 12)),
            ],
          ),
        ],
      );

      disposeInlineSpanRecognizers(span);

      expect(rootRecognizer.disposeCount, 1);
      expect(childRecognizer.disposeCount, 1);
      expect(nestedRecognizer.disposeCount, 1);
    });

    test('deduplicates shared recognizer so it is disposed only once', () {
      final shared = _TrackingTapGestureRecognizer();
      final distinct = _TrackingTapGestureRecognizer();

      final span = TextSpan(
        text: 'a ',
        recognizer: shared,
        children: <InlineSpan>[
          TextSpan(text: 'b ', recognizer: shared),
          TextSpan(
            text: 'c ',
            recognizer: distinct,
            children: <InlineSpan>[
              TextSpan(text: 'd', recognizer: shared),
            ],
          ),
        ],
      );

      disposeInlineSpanRecognizers(span);

      expect(shared.disposeCount, 1);
      expect(distinct.disposeCount, 1);
    });
  });

  group('ManagedRichText (direct textSpan)', () {
    testWidgets(
      'keeps recognizer active while mounted and disposes on unmount',
      (tester) async {
        var tapCount = 0;
        final recognizer = _TrackingTapGestureRecognizer()
          ..onTap = () => tapCount++;

        await tester.pumpWidget(
          _wrap(
            ManagedRichText(
              TextSpan(
                text: 'TapMePlease',
                recognizer: recognizer,
              ),
            ),
          ),
        );

        expect(recognizer.disposeCount, 0);
        await tester.tap(find.byType(ManagedRichText));
        await tester.pump();
        expect(tapCount, 1);
        expect(recognizer.disposeCount, 0);

        // Unmount widget -> recognizer must be disposed exactly once.
        await tester.pumpWidget(_wrap(const SizedBox.shrink()));
        expect(recognizer.disposeCount, 1);
      },
    );

    testWidgets(
      'replacing textSpan disposes removed recognizers and preserves shared/new ones',
      (tester) async {
        var oldTaps = 0;
        var sharedTaps = 0;
        var newTaps = 0;

        final oldOnly = _TrackingTapGestureRecognizer()
          ..onTap = () => oldTaps++;
        final shared = _TrackingTapGestureRecognizer()
          ..onTap = () => sharedTaps++;
        final newOnly = _TrackingTapGestureRecognizer()
          ..onTap = () => newTaps++;

        final firstSpan = TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'OLD ', recognizer: oldOnly),
            TextSpan(text: 'SHARED', recognizer: shared),
          ],
        );

        await tester.pumpWidget(_wrap(ManagedRichText(firstSpan)));
        expect(oldOnly.disposeCount, 0);
        expect(shared.disposeCount, 0);

        final secondSpan = TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'SHARED ', recognizer: shared),
            TextSpan(text: 'NEW_TEXT', recognizer: newOnly),
          ],
        );

        await tester.pumpWidget(_wrap(ManagedRichText(secondSpan)));

        expect(oldOnly.disposeCount, 1);
        expect(shared.disposeCount, 0);
        expect(newOnly.disposeCount, 0);
        expect(oldTaps, 0);

        // Tap left side (SHARED) and right side (NEW_TEXT).
        final rect = tester.getRect(find.byType(ManagedRichText));
        await tester.tapAt(Offset(rect.left + 8, rect.center.dy));
        await tester.pump();
        expect(sharedTaps, 1);

        await tester.tapAt(Offset(rect.right - 8, rect.center.dy));
        await tester.pump();
        expect(newTaps, 1);

        // Unmount disposes both remaining recognizers exactly once.
        await tester.pumpWidget(_wrap(const SizedBox.shrink()));
        expect(oldOnly.disposeCount, 1);
        expect(shared.disposeCount, 1);
        expect(newOnly.disposeCount, 1);
      },
    );

    testWidgets(
      'rebuilding with identical span instance does not dispose recognizer',
      (tester) async {
        var tapCount = 0;
        final recognizer = _TrackingTapGestureRecognizer()
          ..onTap = () => tapCount++;
        final span = TextSpan(text: 'IdenticalSpan', recognizer: recognizer);

        await tester.pumpWidget(
          _wrap(
            ManagedRichText(
              span,
              maxLines: 1,
            ),
          ),
        );

        // Rebuild with a different property but the exact same span object.
        await tester.pumpWidget(
          _wrap(
            ManagedRichText(
              span,
              maxLines: 2,
              style: const TextStyle(fontSize: 18),
            ),
          ),
        );

        expect(recognizer.disposeCount, 0);

        await tester.tap(find.byType(ManagedRichText));
        await tester.pump();
        expect(tapCount, 1);

        await tester.pumpWidget(_wrap(const SizedBox.shrink()));
        expect(recognizer.disposeCount, 1);
      },
    );
  });

  group('ManagedRichText.builder', () {
    testWidgets(
      'disposes previous built recognizers on rebuild, preserves shared/identical, and disposes on unmount',
      (tester) async {
        var taps1 = 0;
        var tapsShared = 0;
        var taps2 = 0;

        final r1 = _TrackingTapGestureRecognizer()..onTap = () => taps1++;
        final shared = _TrackingTapGestureRecognizer()
          ..onTap = () => tapsShared++;
        final r2 = _TrackingTapGestureRecognizer()..onTap = () => taps2++;

        final span1 = TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'FIRST ', recognizer: r1),
            TextSpan(text: 'KEEP', recognizer: shared),
          ],
        );
        final span2 = TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'KEEP ', recognizer: shared),
            TextSpan(text: 'SECOND', recognizer: r2),
          ],
        );

        late StateSetter setHostState;
        InlineSpan currentSpan = span1;

        await tester.pumpWidget(
          _wrap(
            StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return ManagedRichText.builder(
                  spanBuilder: (_) => currentSpan,
                );
              },
            ),
          ),
        );

        expect(r1.disposeCount, 0);
        expect(shared.disposeCount, 0);

        // Rebuild returning identical span1 -> nothing disposed.
        setHostState(() {});
        await tester.pump();
        expect(r1.disposeCount, 0);
        expect(shared.disposeCount, 0);

        // Tap FIRST before replacement.
        final rect1 = tester.getRect(find.byType(ManagedRichText));
        await tester.tapAt(Offset(rect1.left + 8, rect1.center.dy));
        await tester.pump();
        expect(taps1, 1);

        // Switch builder output to span2 -> r1 disposed, shared & r2 alive.
        setHostState(() => currentSpan = span2);
        await tester.pump();
        expect(r1.disposeCount, 1);
        expect(shared.disposeCount, 0);
        expect(r2.disposeCount, 0);

        final rect2 = tester.getRect(find.byType(ManagedRichText));
        await tester.tapAt(Offset(rect2.left + 8, rect2.center.dy));
        await tester.pump();
        expect(tapsShared, 1);

        await tester.tapAt(Offset(rect2.right - 8, rect2.center.dy));
        await tester.pump();
        expect(taps2, 1);

        // Unmount disposes shared and r2 once.
        await tester.pumpWidget(_wrap(const SizedBox.shrink()));
        expect(r1.disposeCount, 1);
        expect(shared.disposeCount, 1);
        expect(r2.disposeCount, 1);
      },
    );
  });

  group('SpanRecognizerScope', () {
    testWidgets(
      'manages recognizer lifecycle across updates, identical rebuilds, and unmount',
      (tester) async {
        var oldTaps = 0;
        var sharedTaps = 0;
        var newTaps = 0;

        final oldRec = _TrackingTapGestureRecognizer()..onTap = () => oldTaps++;
        final sharedRec = _TrackingTapGestureRecognizer()
          ..onTap = () => sharedTaps++;
        final newRec = _TrackingTapGestureRecognizer()..onTap = () => newTaps++;

        final spanA = TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'ALPHA ', recognizer: oldRec),
            TextSpan(text: 'SHARED', recognizer: sharedRec),
          ],
        );

        await tester.pumpWidget(
          _wrap(
            SpanRecognizerScope(
              textSpan: spanA,
              builder: (_, span) => Text.rich(span),
            ),
          ),
        );

        final rectA = tester.getRect(find.byType(SpanRecognizerScope));
        await tester.tapAt(Offset(rectA.left + 8, rectA.center.dy));
        await tester.pump();
        expect(oldTaps, 1);

        // Identical span rebuild does not dispose.
        await tester.pumpWidget(
          _wrap(
            SpanRecognizerScope(
              textSpan: spanA,
              builder: (_, span) => Text.rich(span),
            ),
          ),
        );
        expect(oldRec.disposeCount, 0);
        expect(sharedRec.disposeCount, 0);

        // Replace with spanB sharing sharedRec.
        final spanB = TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'SHARED ', recognizer: sharedRec),
            TextSpan(text: 'BETA', recognizer: newRec),
          ],
        );
        await tester.pumpWidget(
          _wrap(
            SpanRecognizerScope(
              textSpan: spanB,
              builder: (_, span) => Text.rich(span),
            ),
          ),
        );

        expect(oldRec.disposeCount, 1);
        expect(sharedRec.disposeCount, 0);
        expect(newRec.disposeCount, 0);

        final rectB = tester.getRect(find.byType(SpanRecognizerScope));
        await tester.tapAt(Offset(rectB.left + 8, rectB.center.dy));
        await tester.pump();
        expect(sharedTaps, 1);

        await tester.tapAt(Offset(rectB.right - 8, rectB.center.dy));
        await tester.pump();
        expect(newTaps, 1);

        // Unmount disposes remaining recognizers once.
        await tester.pumpWidget(_wrap(const SizedBox.shrink()));
        expect(oldRec.disposeCount, 1);
        expect(sharedRec.disposeCount, 1);
        expect(newRec.disposeCount, 1);
      },
    );
  });
}
