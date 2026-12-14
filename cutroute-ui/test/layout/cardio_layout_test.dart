import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/cardio/cardio_repository.dart';
import 'package:cutroute/screens/cardio_session_form_screen.dart';
import 'package:cutroute/screens/cardio_tracking_screen.dart';
import '../test_utils/layout_harness.dart';

class _MockCardioRepository extends Mock implements CardioRepository {}

class _RecordingCanvas implements Canvas {
  final List<Rect> drawnRects = [];

  @override
  void drawRect(Rect rect, Paint paint) {
    drawnRects.add(rect);
  }

  @override
  void drawRRect(RRect rrect, Paint paint) {
    drawnRects.add(rrect.outerRect);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late _MockCardioRepository repo;
  final fixedNow = DateTime(2026, 12, 14, 12, 30);

  setUp(() {
    repo = _MockCardioRepository();
    when(() => repo.listSteps(days: any(named: 'days'))).thenAnswer(
      (_) async => [
        StepDay(
          id: 'st-1',
          userId: 'u1',
          stepCount: 8420,
          date: '2026-12-08',
          createdAt: DateTime.utc(2026, 12, 8),
          updatedAt: DateTime.utc(2026, 12, 8),
        ),
        StepDay(
          id: 'st-2',
          userId: 'u1',
          stepCount: 11250,
          date: '2026-12-14',
          createdAt: DateTime.utc(2026, 12, 14),
          updatedAt: DateTime.utc(2026, 12, 14),
        ),
      ],
    );
    when(() => repo.listSessions(days: any(named: 'days'))).thenAnswer(
      (_) async => [
        CardioSession(
          id: 's1',
          userId: 'u1',
          activityType: CardioType.running,
          intensity: CardioIntensity.high,
          durationMinutes: 45,
          caloriesBurned: 420,
          distanceKm: 7.5,
          date: '2026-12-14',
          createdAt: DateTime.utc(2026, 12, 14, 9),
          updatedAt: DateTime.utc(2026, 12, 14, 9),
        ),
        CardioSession(
          id: 's2',
          userId: 'u1',
          activityType: null,
          intensity: null,
          durationMinutes: 25,
          date: '2026-12-08',
          createdAt: DateTime.utc(2026, 12, 8, 9),
          updatedAt: DateTime.utc(2026, 12, 8, 9),
        ),
      ],
    );
  });

  group('CardioTrackingScreen layout at 360x640', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('with sessions, steps and calories at ${scale}x', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          const CardioTrackingScreen(),
          textScale: scale,
          overrides: [
            cardioRepositoryProvider.overrideWithValue(repo),
            cardioClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Change'),
            matching: find.byType(OutlinedButton),
          ),
        );
        expectMinTapTarget(tester, find.byTooltip('Delete Running session'));
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Log a session'),
            matching: find.byType(InkWell),
          ),
        );
        expectMinTapTarget(
          tester,
          find.byKey(const Key('week-day-2026-12-08')),
        );

        // No horizontal scroller at any text scale; all 7 days stacked oldest-to-newest
        // inside the Last 7 days card width, Today last, each >= 48 dp.
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Scrollable &&
                (w.axisDirection == AxisDirection.left ||
                    w.axisDirection == AxisDirection.right),
          ),
          findsNothing,
        );
        final cardFinder = find
            .ancestor(
              of: find.text('Last 7 days'),
              matching: find.byType(Container),
            )
            .first;
        final cardRect = tester.getRect(cardFinder);
        double previousTop = -1;
        for (var d = 8; d <= 14; d++) {
          final key = Key('week-day-2026-12-${d.toString().padLeft(2, '0')}');
          final rowFinder = find.byKey(key);
          expect(rowFinder, findsOneWidget);
          expectMinTapTarget(tester, rowFinder);
          final rowRect = tester.getRect(rowFinder);
          expect(rowRect.left, greaterThanOrEqualTo(cardRect.left));
          expect(rowRect.right, lessThanOrEqualTo(cardRect.right));
          expect(rowRect.top, greaterThan(previousTop));
          previousTop = rowRect.top;
        }
        expect(
          find.descendant(
            of: find.byKey(const Key('week-day-2026-12-14')),
            matching: find.text('Today'),
          ),
          findsOneWidget,
        );
        expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
        expect(
          tester.getRect(find.text('Log a session')).bottom,
          lessThanOrEqualTo(640),
        );
      });

      testWidgets(
        'with largest allowed numbers (100,000 steps, 600 min, 5,000 kcal, 500 km) at ${scale}x',
        (tester) async {
          when(() => repo.listSteps(days: any(named: 'days'))).thenAnswer(
            (_) async => [
              StepDay(
                id: 'st-max',
                userId: 'u1',
                stepCount: 100000,
                date: '2026-12-14',
                createdAt: DateTime.utc(2026, 12, 14),
                updatedAt: DateTime.utc(2026, 12, 14),
              ),
            ],
          );
          when(() => repo.listSessions(days: any(named: 'days'))).thenAnswer(
            (_) async => [
              CardioSession(
                id: 's-max',
                userId: 'u1',
                activityType: CardioType.cycling,
                intensity: CardioIntensity.high,
                durationMinutes: 600,
                caloriesBurned: 5000,
                distanceKm: 500,
                date: '2026-12-14',
                createdAt: DateTime.utc(2026, 12, 14, 9),
                updatedAt: DateTime.utc(2026, 12, 14, 9),
              ),
            ],
          );

          await pumpAtScale(
            tester,
            const CardioTrackingScreen(),
            textScale: scale,
            overrides: [
              cardioRepositoryProvider.overrideWithValue(repo),
              cardioClockProvider.overrideWithValue(() => fixedNow),
            ],
          );
          await tester.pumpAndSettle();

          expectNoOverflow(tester);
          expect(
            tester.getRect(find.text('Log a session')).bottom,
            lessThanOrEqualTo(640),
          );
        },
      );

      testWidgets('steps sheet with 100,000 steps at ${scale}x', (
        tester,
      ) async {
        when(() => repo.listSteps(days: any(named: 'days'))).thenAnswer(
          (_) async => [
            StepDay(
              id: 'st-max',
              userId: 'u1',
              stepCount: 100000,
              date: '2026-12-14',
              createdAt: DateTime.utc(2026, 12, 14),
              updatedAt: DateTime.utc(2026, 12, 14),
            ),
          ],
        );
        await pumpAtScale(
          tester,
          const CardioTrackingScreen(),
          textScale: scale,
          overrides: [
            cardioRepositoryProvider.overrideWithValue(repo),
            cardioClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Change'));
        await tester.tap(find.text('Change'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        expect(
          tester.getRect(find.text('Save')).bottom,
          lessThanOrEqualTo(640),
        );
        expectMinTapTarget(
          tester,
          find.ancestor(of: find.text('Save'), matching: find.byType(InkWell)),
        );
      });
    }
  });

  group('CardioSessionFormScreen layout at 360x640', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('renders form cleanly at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          const CardioSessionFormScreen(),
          textScale: scale,
          overrides: [
            cardioRepositoryProvider.overrideWithValue(repo),
            cardioClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Running'));
        await tester.tap(find.text('Running'));
        await tester.ensureVisible(find.text('High'));
        await tester.tap(find.text('High'));
        await tester.ensureVisible(find.byType(TextField).at(0));
        await tester.enterText(find.byType(TextField).at(0), '600');
        await tester.ensureVisible(find.byType(TextField).at(1));
        await tester.enterText(find.byType(TextField).at(1), '500');
        await tester.ensureVisible(find.byType(TextField).at(2));
        await tester.enterText(find.byType(TextField).at(2), '5000');
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expect(
          tester.getRect(find.text('Save session')).bottom,
          lessThanOrEqualTo(640),
        );
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Save session'),
            matching: find.byType(InkWell),
          ),
        );
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Change day'),
            matching: find.byType(OutlinedButton),
          ),
        );
      });
    }
  });

  group('Last 7 days equal bar scale and column alignment', () {
    final cases = <(double width, double scale)>[
      for (final width in [390.0, 360.0])
        for (final scale in [1.0, 1.3, 2.0]) (width, scale),
      (480.0, 1.0), // Exercises single-line mode even with Ahem test font.
    ];
    for (final (width, scale) in cases) {
      testWidgets(
        'bars share left edge and width and fill proportionally at ${width.toInt()} wide ${scale}x',
        (tester) async {
          when(() => repo.listSteps(days: any(named: 'days'))).thenAnswer(
            (_) async => [
              StepDay(
                id: 'st-9',
                userId: 'u1',
                stepCount: 0,
                date: '2026-12-09',
                createdAt: DateTime.utc(2026, 12, 9),
                updatedAt: DateTime.utc(2026, 12, 9),
              ),
              StepDay(
                id: 'st-10',
                userId: 'u1',
                stepCount: 9100,
                date: '2026-12-10',
                createdAt: DateTime.utc(2026, 12, 10),
                updatedAt: DateTime.utc(2026, 12, 10),
              ),
              StepDay(
                id: 'st-14',
                userId: 'u1',
                stepCount: 5000,
                date: '2026-12-14',
                createdAt: DateTime.utc(2026, 12, 14),
                updatedAt: DateTime.utc(2026, 12, 14),
              ),
            ],
          );
          when(() => repo.listSessions(days: any(named: 'days'))).thenAnswer(
            (_) async => [
              CardioSession(
                id: 's-9',
                userId: 'u1',
                activityType: CardioType.running,
                intensity: CardioIntensity.moderate,
                durationMinutes: 90,
                date: '2026-12-09',
                createdAt: DateTime.utc(2026, 12, 9, 9),
                updatedAt: DateTime.utc(2026, 12, 9, 9),
              ),
              CardioSession(
                id: 's-10',
                userId: 'u1',
                activityType: CardioType.cycling,
                intensity: CardioIntensity.high,
                durationMinutes: 120,
                date: '2026-12-10',
                createdAt: DateTime.utc(2026, 12, 10, 9),
                updatedAt: DateTime.utc(2026, 12, 10, 9),
              ),
              CardioSession(
                id: 's-14',
                userId: 'u1',
                activityType: CardioType.walking,
                intensity: CardioIntensity.low,
                durationMinutes: 60,
                date: '2026-12-14',
                createdAt: DateTime.utc(2026, 12, 14, 9),
                updatedAt: DateTime.utc(2026, 12, 14, 9),
              ),
            ],
          );

          await pumpAtScale(
            tester,
            const CardioTrackingScreen(),
            width: width,
            height: width == 360.0 ? 640.0 : 844.0,
            textScale: scale,
            overrides: [
              cardioRepositoryProvider.overrideWithValue(repo),
              cardioClockProvider.overrideWithValue(() => fixedNow),
            ],
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          const barMinutesByDate = <String, int>{
            '2026-12-09': 90,
            '2026-12-10': 120,
            '2026-12-14': 60,
          };

          final trackLefts = <double>[];
          final trackWidths = <double>[];
          final filledByDate = <String, double>{};

          for (final entry in barMinutesByDate.entries) {
            final rowFinder = find.byKey(Key('week-day-${entry.key}'));
            final indicatorFinder = find.descendant(
              of: rowFinder,
              matching: find.byType(LinearProgressIndicator),
            );
            expect(indicatorFinder, findsOneWidget);

            final customPaintFinder = find.descendant(
              of: indicatorFinder,
              matching: find.byType(CustomPaint),
            );
            expect(customPaintFinder, findsOneWidget);

            final customPaint = tester.widget<CustomPaint>(customPaintFinder);
            final paintSize = tester.getSize(customPaintFinder);
            final paintTopLeft = tester.getTopLeft(customPaintFinder);
            final canvas = _RecordingCanvas();
            customPaint.painter!.paint(canvas, paintSize);

            expect(canvas.drawnRects.length, greaterThanOrEqualTo(2));
            final trackRect = canvas.drawnRects[0];
            final fillRect = canvas.drawnRects[1];

            trackLefts.add(paintTopLeft.dx + trackRect.left);
            trackWidths.add(trackRect.width);
            filledByDate[entry.key] = fillRect.width;
          }

          for (var i = 1; i < trackLefts.length; i++) {
            expect(trackLefts[i], closeTo(trackLefts[0], 0.01));
            expect(trackWidths[i], closeTo(trackWidths[0], 0.01));
          }
          expect(trackWidths[0], greaterThan(0));

          for (final entry in barMinutesByDate.entries) {
            final ratio = filledByDate[entry.key]! / trackWidths[0];
            expect(ratio, closeTo(entry.value / 120.0, 0.001));
          }
          expect(
            filledByDate['2026-12-10']!,
            greaterThan(filledByDate['2026-12-09']!),
          );
          expect(
            filledByDate['2026-12-09']!,
            greaterThan(filledByDate['2026-12-14']!),
          );

          // Minutes column is right-aligned across all 7 rows.
          final minutesRights = <double>[];
          for (var d = 8; d <= 14; d++) {
            final date = '2026-12-${d.toString().padLeft(2, '0')}';
            final rowFinder = find.byKey(Key('week-day-$date'));
            final expectedText = barMinutesByDate.containsKey(date)
                ? '${barMinutesByDate[date]} min'
                : 'None';
            final textFinder = find.descendant(
              of: rowFinder,
              matching: find.text(expectedText),
            );
            expect(textFinder, findsOneWidget);
            minutesRights.add(tester.getRect(textFinder).right);
          }
          for (var i = 1; i < minutesRights.length; i++) {
            expect(minutesRights[i], closeTo(minutesRights[0], 0.5));
          }

          // Steps column is right-aligned when steps sit in a single-line column.
          final stepsTexts = <String, String>{
            '2026-12-08': 'Not typed in',
            '2026-12-09': '0 steps',
            '2026-12-10': '9,100 steps',
            '2026-12-11': 'Not typed in',
            '2026-12-12': 'Not typed in',
            '2026-12-13': 'Not typed in',
            '2026-12-14': '5,000 steps',
          };
          final stepsRights = <double>[];
          for (final entry in stepsTexts.entries) {
            final rowFinder = find.byKey(Key('week-day-${entry.key}'));
            final textFinder = find.descendant(
              of: rowFinder,
              matching: find.text(entry.value),
            );
            expect(textFinder, findsOneWidget);
            stepsRights.add(tester.getRect(textFinder).right);
          }
          for (var i = 1; i < stepsRights.length; i++) {
            expect(stepsRights[i], closeTo(stepsRights[0], 0.5));
          }
        },
      );
    }
  });
}
