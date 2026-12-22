import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/workouts/calendar_strip.dart';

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
  });
}
