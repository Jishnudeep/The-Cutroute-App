import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/core/widgets/number_stepper.dart';
import '../../test_utils/layout_harness.dart';

double _drawnBaselineY(WidgetTester tester, Finder finder) {
  final para = tester.renderObject(finder) as RenderParagraph;
  final distance = para.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  return para.localToGlobal(Offset(0, distance)).dy;
}

void _expectSingleLineFits(
  WidgetTester tester,
  Finder finder,
  Rect availableBounds,
  String label,
) {
  final para = tester.renderObject(finder) as RenderParagraph;
  final text = para.text.toPlainText();
  final boxes = para.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: text.length),
  );
  expect(
    boxes.map((b) => b.top.round()).toSet().length,
    1,
    reason: '$label "$text" must stay on one line',
  );
  final painter = TextPainter(
    text: para.text,
    textDirection: para.textDirection,
    textScaler: para.textScaler,
    textAlign: para.textAlign,
    locale: para.locale,
    strutStyle: para.strutStyle,
    textHeightBehavior: para.textHeightBehavior,
    textWidthBasis: para.textWidthBasis,
    maxLines: 1,
  )..layout();
  try {
    expect(
      painter.width,
      lessThanOrEqualTo(para.size.width + 0.01),
      reason: '$label must not be clipped',
    );
  } finally {
    painter.dispose();
  }
  final rect = tester.getRect(finder);
  expect(
    rect.left,
    greaterThanOrEqualTo(availableBounds.left - 0.5),
    reason: '$label left edge must stay within available space',
  );
  expect(
    rect.right,
    lessThanOrEqualTo(availableBounds.right + 0.5),
    reason: '$label right edge must stay within available space',
  );
}

void main() {
  Widget wrap(Widget child) => MaterialApp(
    theme: AppTheme.darkTheme,
    home: Scaffold(body: Center(child: child)),
  );

  group('NumberStepper edit dialog', () {
    testWidgets(
      'keeps dialog open with plain message on NaN, Infinity, unreadable, and out-of-range',
      (tester) async {
        final changes = <num>[];
        await tester.pumpWidget(
          wrap(
            NumberStepper(
              label: 'Weight',
              value: 60.0,
              unit: 'kg',
              step: 2.5,
              min: 0,
              max: 1000,
              onChanged: changes.add,
            ),
          ),
        );

        await tester.tap(find.text('60.0'));
        await tester.pumpAndSettle();
        expect(find.text('Edit Weight'), findsOneWidget);

        for (final bad in const [
          'NaN',
          'Infinity',
          '-Infinity',
          '1e999',
          'abc',
          '-1',
          '1000.5',
        ]) {
          await tester.enterText(find.byType(TextField), bad);
          await tester.tap(find.text('Save'));
          await tester.pumpAndSettle();

          expect(find.text('Edit Weight'), findsOneWidget);
          expect(
            find.text('Enter a number between 0 and 1000.'),
            findsOneWidget,
          );
          expect(changes, isEmpty);
        }

        // Valid comma decimal closes dialog and passes parsed value
        await tester.enterText(find.byType(TextField), '62,5');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Edit Weight'), findsNothing);
        expect(changes, [62.5]);
      },
    );

    testWidgets(
      'whole-number stepper rejects decimals and out-of-range values with plain message',
      (tester) async {
        final changes = <num>[];
        await tester.pumpWidget(
          wrap(
            NumberStepper(
              label: 'Reps',
              value: 10,
              unit: 'reps',
              step: 1,
              min: 0,
              max: 100,
              onChanged: changes.add,
            ),
          ),
        );

        await tester.tap(find.text('10'));
        await tester.pumpAndSettle();

        for (final bad in const ['8.5', '101', '-1', 'NaN']) {
          await tester.enterText(find.byType(TextField), bad);
          await tester.tap(find.text('Save'));
          await tester.pumpAndSettle();

          expect(find.text('Edit Reps'), findsOneWidget);
          expect(
            find.text('Enter a number between 0 and 100.'),
            findsOneWidget,
          );
          expect(changes, isEmpty);
        }

        await tester.enterText(find.byType(TextField), '12');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Edit Reps'), findsNothing);
        expect(changes, [12]);
      },
    );
  });

  group('NumberStepper standard style unchanged', () {
    testWidgets('unit stays centered below the number', (tester) async {
      await tester.pumpWidget(
        wrap(
          NumberStepper(
            label: 'Weight',
            value: 60.0,
            unit: 'kg',
            step: 2.5,
            min: 0,
            max: 1000,
            onChanged: (_) {},
          ),
        ),
      );

      final numRect = tester.getRect(find.text('60.0'));
      final unitRect = tester.getRect(find.text('kg'));
      expect(unitRect.top, greaterThanOrEqualTo(numRect.bottom - 0.5));
      expect(unitRect.center.dx, closeTo(numRect.center.dx, 0.5));
    });
  });

  group('NumberStepper orange panel baseline and fit', () {
    Widget orangeWrap(Widget child) => OrangeThemeScope(
      child: Scaffold(
        backgroundColor: OrangeColors.accent,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: child,
          ),
        ),
      ),
    );

    final cases = <({double w, double h, bool compact, double scale})>[
      (w: 390, h: 844, compact: false, scale: 1.0),
      (w: 390, h: 844, compact: false, scale: 1.3),
      (w: 390, h: 844, compact: false, scale: 2.0),
      (w: 360, h: 640, compact: true, scale: 1.0),
      (w: 360, h: 640, compact: true, scale: 1.3),
      (w: 360, h: 640, compact: true, scale: 2.0),
    ];

    for (final c in cases) {
      final tag =
          '${c.w.toInt()}x${c.h.toInt()} ${c.compact ? "compact" : "normal"} @ ${c.scale}x';

      for (final item
          in const <({String label, num value, String unit, String text})>[
            (label: 'Weight', value: 80, unit: 'kg', text: '80'),
            (label: 'Reps', value: 8, unit: 'reps', text: '8'),
            (label: 'Weight', value: 102.5, unit: 'kg', text: '102.5'),
          ]) {
        testWidgets(
          '${item.label} ${item.text} ${item.unit}: baseline, single-line, no clip ($tag)',
          (tester) async {
            await pumpAtScale(
              tester,
              orangeWrap(
                NumberStepper(
                  label: item.label,
                  value: item.value,
                  unit: item.unit,
                  step: item.unit == 'kg' ? 2.5 : 1,
                  min: 0,
                  max: 1000,
                  onOrangePanel: true,
                  compact: c.compact,
                  onChanged: (_) {},
                ),
              ),
              width: c.w,
              height: c.h,
              textScale: c.scale,
            );
            await tester.pumpAndSettle();
            expectNoOverflow(tester);

            final numFinder = find.text(item.text);
            final unitFinder = find.text(item.unit);
            expect(numFinder, findsOneWidget);
            expect(unitFinder, findsOneWidget);

            final availableBounds = tester.getRect(
              find.descendant(
                of: find.byType(NumberStepper),
                matching: find.byType(LayoutBuilder),
              ),
            );
            _expectSingleLineFits(
              tester,
              numFinder,
              availableBounds,
              '${item.text} ($tag)',
            );
            _expectSingleLineFits(
              tester,
              unitFinder,
              availableBounds,
              '${item.unit} ($tag)',
            );

            final numRect = tester.getRect(numFinder);
            final unitRect = tester.getRect(unitFinder);
            final sideBySide = unitRect.top < numRect.bottom - 1.0;

            if (sideBySide) {
              final numBaseline = _drawnBaselineY(tester, numFinder);
              final unitBaseline = _drawnBaselineY(tester, unitFinder);
              expect(
                unitBaseline,
                closeTo(numBaseline, 0.5),
                reason:
                    'Unit "${item.unit}" baseline ($unitBaseline) must match '
                    'number "${item.text}" baseline ($numBaseline) at $tag',
              );
              expect(
                unitRect.left,
                greaterThanOrEqualTo(numRect.right),
                reason: 'Unit should sit to the right of the number at $tag',
              );
            } else {
              expect(
                unitRect.top,
                greaterThanOrEqualTo(numRect.bottom - 0.5),
                reason: 'Stacked unit must sit below the number at $tag',
              );
            }

            // Ensure side-by-side baseline assertions are actually exercised
            // for values that fit at 1.0x and 1.3x.
            if (c.scale <= 1.3 && item.text != '102.5') {
              expect(
                sideBySide,
                isTrue,
                reason:
                    '${item.text} ${item.unit} should fit side by side at $tag',
              );
            }
          },
        );
      }
    }

    testWidgets(
      'short value and unit share alphabetic baseline even at 2.0x text scale',
      (tester) async {
        for (final c in const [
          (w: 390.0, h: 844.0, compact: false),
          (w: 360.0, h: 640.0, compact: true),
        ]) {
          final tag =
              '${c.w.toInt()}x${c.h.toInt()} ${c.compact ? "compact" : "normal"} @ 2.0x';
          await pumpAtScale(
            tester,
            orangeWrap(
              NumberStepper(
                label: 'Weight',
                value: 8,
                unit: 'kg',
                step: 2.5,
                min: 0,
                max: 1000,
                onOrangePanel: true,
                compact: c.compact,
                onChanged: (_) {},
              ),
            ),
            width: c.w,
            height: c.h,
            textScale: 2.0,
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          final numFinder = find.text('8');
          final unitFinder = find.text('kg');
          final availableBounds = tester.getRect(
            find.descendant(
              of: find.byType(NumberStepper),
              matching: find.byType(LayoutBuilder),
            ),
          );
          _expectSingleLineFits(tester, numFinder, availableBounds, '8 ($tag)');
          _expectSingleLineFits(
            tester,
            unitFinder,
            availableBounds,
            'kg ($tag)',
          );

          final numRect = tester.getRect(numFinder);
          final unitRect = tester.getRect(unitFinder);
          expect(
            unitRect.top,
            lessThan(numRect.bottom - 1.0),
            reason: '8 kg fits side by side at $tag',
          );
          expect(
            _drawnBaselineY(tester, unitFinder),
            closeTo(_drawnBaselineY(tester, numFinder), 0.5),
            reason: 'kg and 8 must share an alphabetic baseline at $tag',
          );
        }
      },
    );
  });
}
