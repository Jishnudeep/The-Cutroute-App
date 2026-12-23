import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/features/workouts/calendar_strip.dart';
import '../../test_utils/layout_harness.dart';

void main() {
  group('calendarScrollOffset', () {
    test('the first day needs no scrolling', () {
      expect(
        calendarScrollOffset(
          dayOfMonth: 1,
          daysInMonth: 31,
          viewportWidth: 264,
        ),
        0,
      );
    });

    test('centres a mid-month day in the viewport', () {
      // Item 23 starts at 22 * (48 + 8) = 1232; its centre is 1256; half the viewport is 132.
      expect(
        calendarScrollOffset(
          dayOfMonth: 23,
          daysInMonth: 31,
          viewportWidth: 264,
        ),
        1124,
      );
    });

    test('never scrolls past the end of the month', () {
      // Total content is 31 * 48 + 30 * 8 = 1728; the last position is 1728 - 264.
      expect(
        calendarScrollOffset(
          dayOfMonth: 31,
          daysInMonth: 31,
          viewportWidth: 264,
        ),
        1464,
      );
    });

    test('does not scroll when the whole month fits', () {
      expect(
        calendarScrollOffset(
          dayOfMonth: 15,
          daysInMonth: 28,
          viewportWidth: 2000,
        ),
        0,
      );
    });
  });

  group('WorkoutCalendarStrip', () {
    Future<void> pumpStrip(WidgetTester tester, DateTime today) async {
      tester.view.physicalSize = const Size(360, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: WorkoutCalendarStrip(
                today: today,
                workoutDays: const {20},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('opens with today in view on a phone-width screen', (
      tester,
    ) async {
      await pumpStrip(tester, DateTime(2026, 10, 23));

      final todayCenter = tester.getCenter(find.text('23'));
      expect(todayCenter.dx, inInclusiveRange(0, 360));
    });

    testWidgets('still shows the first day when today is early in the month', (
      tester,
    ) async {
      await pumpStrip(tester, DateTime(2026, 10, 2));

      expect(tester.getCenter(find.text('1')).dx, inInclusiveRange(0, 360));
      expect(tester.getCenter(find.text('2')).dx, inInclusiveRange(0, 360));
    });

    testWidgets(
      'shows the workout dot on a workout day and not on a day without a workout',
      (tester) async {
        final handle = tester.ensureSemantics();

        await pumpStrip(tester, DateTime(2026, 10, 21));

        Finder dotInside(String label) => find.descendant(
          of: find.bySemanticsLabel(label),
          matching: find.byWidgetPredicate((w) {
            if (w is! Container) return false;
            final dec = w.decoration;
            return dec is BoxDecoration &&
                dec.shape == BoxShape.circle &&
                dec.color == OrangeColors.accent;
          }),
        );

        expect(dotInside('Tuesday 20 October, workout done'), findsOneWidget);
        expect(dotInside('Wednesday 21 October, no workout'), findsNothing);
        handle.dispose();
      },
    );

    for (final size in const [(360.0, 640.0), (390.0, 844.0)]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'calendar strip holds trained days at ${size.$1.toInt()}x${size.$2.toInt()} @ ${scale}x with 12sp weekday',
          (tester) async {
            final handle = tester.ensureSemantics();
            await pumpAtScale(
              tester,
              Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(24),
                  child: WorkoutCalendarStrip(
                    today: DateTime(2026, 12, 15),
                    workoutDays: const {14, 15, 16},
                    onDayTap: (_) {},
                  ),
                ),
              ),
              width: size.$1,
              height: size.$2,
              textScale: scale,
            );
            await tester.pumpAndSettle();
            expectNoOverflow(tester);

            for (final label in const [
              'Monday 14 December, workout done',
              'Tuesday 15 December, workout done',
              'Wednesday 16 December, workout done',
            ]) {
              expectMinTapTarget(tester, find.bySemanticsLabel(label));
            }

            final weekdayText = tester.widget<Text>(
              find.descendant(
                of: find.bySemanticsLabel('Tuesday 15 December, workout done'),
                matching: find.text('T'),
              ),
            );
            expect(weekdayText.style?.fontSize, greaterThanOrEqualTo(12));
            handle.dispose();
          },
        );
      }
    }
  });
}
