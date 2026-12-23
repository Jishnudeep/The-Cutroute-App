import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/cardio/cardio_logic.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/cardio/cardio_validation.dart';

CardioSession _session({
  String id = 's1',
  CardioType? activityType = CardioType.running,
  CardioIntensity? intensity = CardioIntensity.moderate,
  int durationMinutes = 30,
  int? caloriesBurned,
  double? distanceKm,
  required String date,
  DateTime? createdAt,
}) {
  return CardioSession(
    id: id,
    userId: 'u1',
    activityType: activityType,
    intensity: intensity,
    durationMinutes: durationMinutes,
    caloriesBurned: caloriesBurned,
    distanceKm: distanceKm,
    date: date,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 14, 12),
    updatedAt: createdAt ?? DateTime.utc(2026, 12, 14, 12),
  );
}

StepDay _step({required String date, required int stepCount}) {
  return StepDay(
    id: 'st-$date',
    userId: 'u1',
    stepCount: stepCount,
    date: date,
    createdAt: DateTime.utc(2026, 12, 14, 12),
    updatedAt: DateTime.utc(2026, 12, 14, 12),
  );
}

void main() {
  group('buildCardioWeekSummary', () {
    test(
      'empty sessions and steps returns 7 days oldest to newest with zeros and nulls',
      () {
        final today = DateTime(2026, 12, 14);
        final summary = buildCardioWeekSummary(
          sessions: const [],
          steps: const [],
          today: today,
        );

        expect(summary.days.length, 7);
        expect(summary.days.first.wireDate, '2026-12-08');
        expect(summary.days.last.wireDate, '2026-12-14');
        expect(summary.maxDayMinutes, 0);
        expect(summary.totalMinutes, 0);
        expect(summary.totalSessions, 0);
        expect(summary.totalSteps, 0);
        expect(summary.stepsDaysEntered, 0);
        expect(summary.caloriesBurnedTotal, 0);
        expect(summary.caloriesSessionCount, 0);
        for (final day in summary.days) {
          expect(day.cardioMinutes, 0);
          expect(day.sessionCount, 0);
          expect(day.steps, isNull);
        }
      },
    );

    test(
      'handles gaps, distinguishes 0 steps from not typed, sums only entered calories, and drops out-of-window rows',
      () {
        final today = DateTime(2026, 12, 14);
        final summary = buildCardioWeekSummary(
          sessions: [
            _session(
              id: 's-old-8',
              durationMinutes: 45,
              caloriesBurned: 300,
              date: '2026-12-07', // 8th day back -> outside 7-day view
            ),
            _session(
              id: 's-future',
              durationMinutes: 60,
              caloriesBurned: 500,
              date:
                  '2026-12-15', // timezone ahead -> outside phone's 7-day view
            ),
            _session(
              id: 's-1',
              durationMinutes: 30,
              caloriesBurned: 250,
              date: '2026-12-08',
            ),
            _session(
              id: 's-2',
              durationMinutes: 20,
              caloriesBurned: null,
              date: '2026-12-14',
            ),
            _session(
              id: 's-3',
              durationMinutes: 40,
              caloriesBurned: 170,
              date: '2026-12-14',
            ),
          ],
          steps: [
            _step(date: '2026-12-07', stepCount: 9999), // outside 7 days
            _step(date: '2026-12-08', stepCount: 8420),
            _step(date: '2026-12-10', stepCount: 0), // explicitly 0 typed in
            _step(date: '2026-12-12', stepCount: 10000),
            _step(date: '2026-12-14', stepCount: 5890),
            _step(date: '2026-12-15', stepCount: 7777), // future -> excluded
          ],
          today: today,
        );

        expect(summary.totalMinutes, 90);
        expect(summary.totalSessions, 3);
        expect(summary.maxDayMinutes, 60); // 20 + 40 on 2026-12-14
        expect(summary.totalSteps, 24310);
        expect(summary.stepsDaysEntered, 4); // includes 2026-12-10 (0 steps)
        expect(summary.caloriesBurnedTotal, 420);
        expect(summary.caloriesSessionCount, 2);

        // 2026-12-09 has neither cardio nor steps
        expect(summary.days[1].wireDate, '2026-12-09');
        expect(summary.days[1].cardioMinutes, 0);
        expect(summary.days[1].steps, isNull);

        // 2026-12-10 has 0 steps typed in (not null)
        expect(summary.days[2].wireDate, '2026-12-10');
        expect(summary.days[2].steps, 0);
      },
    );

    test('steps cleanly across month end (Feb -> Mar, non-leap and leap)', () {
      final nonLeap = buildCardioWeekSummary(
        sessions: const [],
        steps: const [],
        today: DateTime(2026, 3, 3),
      );
      expect(nonLeap.days.map((d) => d.wireDate).toList(), [
        '2026-02-25',
        '2026-02-26',
        '2026-02-27',
        '2026-02-28',
        '2026-03-01',
        '2026-03-02',
        '2026-03-03',
      ]);

      final leap = buildCardioWeekSummary(
        sessions: const [],
        steps: const [],
        today: DateTime(2024, 3, 2),
      );
      expect(leap.days.map((d) => d.wireDate).toList(), [
        '2024-02-25',
        '2024-02-26',
        '2024-02-27',
        '2024-02-28',
        '2024-02-29',
        '2024-03-01',
        '2024-03-02',
      ]);
    });

    test('steps cleanly across DST spring-forward and fall-back dates', () {
      final spring = buildCardioWeekSummary(
        sessions: const [],
        steps: const [],
        today: DateTime(2026, 3, 10),
      );
      expect(spring.days.map((d) => d.wireDate).toList(), [
        '2026-03-04',
        '2026-03-05',
        '2026-03-06',
        '2026-03-07',
        '2026-03-08',
        '2026-03-09',
        '2026-03-10',
      ]);

      final fall = buildCardioWeekSummary(
        sessions: const [],
        steps: const [],
        today: DateTime(2026, 11, 4),
      );
      expect(fall.days.map((d) => d.wireDate).toList(), [
        '2026-10-29',
        '2026-10-30',
        '2026-10-31',
        '2026-11-01',
        '2026-11-02',
        '2026-11-03',
        '2026-11-04',
      ]);
    });
  });

  group('filterRecentSessions', () {
    test(
      'keeps 30-day window on phone calendar, includes 8-day-old session, excludes 31-day-old and future',
      () {
        final today = DateTime(2026, 12, 14);
        final sessions = [
          _session(id: 'too-old', date: '2026-11-14'), // 31st day (outside 30)
          _session(id: 'edge-30', date: '2026-11-15'), // 30th day inclusive
          _session(id: 'day-8', date: '2026-12-06'), // >7 days, <=30 days
          _session(
            id: 'today-early',
            date: '2026-12-14',
            createdAt: DateTime.utc(2026, 12, 14, 7),
          ),
          _session(
            id: 'today-late',
            date: '2026-12-14',
            createdAt: DateTime.utc(2026, 12, 14, 18),
          ),
          _session(id: 'future', date: '2026-12-15'),
        ];

        final recent = filterRecentSessions(sessions, today);
        expect(recent.map((s) => s.id).toList(), [
          'today-late',
          'today-early',
          'day-8',
          'edge-30',
        ]);
      },
    );
  });

  group('formatting and rounding', () {
    test('roundDistanceKm rounds to 2 decimals', () {
      expect(roundDistanceKm(5.123), 5.12);
      expect(roundDistanceKm(5.126), 5.13);
      expect(roundDistanceKm(10.0), 10.0);
    });

    test('formatDistanceKm trims trailing zeros cleanly', () {
      expect(formatDistanceKm(5.0), '5');
      expect(formatDistanceKm(5.2), '5.2');
      expect(formatDistanceKm(5.25), '5.25');
    });

    test(
      'formatWeekDaySemanticsLabel builds readable screen-reader strings',
      () {
        expect(
          formatWeekDaySemanticsLabel(
            CardioDaySummary(
              date: DateTime(2026, 12, 8),
              wireDate: '2026-12-08',
              cardioMinutes: 30,
              sessionCount: 1,
              steps: 8420,
            ),
          ),
          'Tuesday 8 December: 30 minutes, 8,420 steps',
        );
        expect(
          formatWeekDaySemanticsLabel(
            CardioDaySummary(
              date: DateTime(2026, 12, 9),
              wireDate: '2026-12-09',
              cardioMinutes: 0,
              sessionCount: 0,
              steps: null,
            ),
          ),
          'Wednesday 9 December: no cardio, steps not typed in',
        );
        expect(
          formatWeekDaySemanticsLabel(
            CardioDaySummary(
              date: DateTime(2026, 12, 10),
              wireDate: '2026-12-10',
              cardioMinutes: 1,
              sessionCount: 1,
              steps: 0,
            ),
          ),
          'Thursday 10 December: 1 minute, 0 steps',
        );
        expect(
          formatWeekDaySemanticsLabel(
            CardioDaySummary(
              date: DateTime(2026, 12, 8),
              wireDate: '2026-12-08',
              cardioMinutes: 30,
              sessionCount: 1,
              steps: null,
            ),
            hasSessions: true,
            hasSteps: false,
          ),
          'Tuesday 8 December: 30 minutes',
        );
        expect(
          formatWeekDaySemanticsLabel(
            CardioDaySummary(
              date: DateTime(2026, 12, 9),
              wireDate: '2026-12-09',
              cardioMinutes: 0,
              sessionCount: 0,
              steps: 8420,
            ),
            hasSessions: false,
            hasSteps: true,
          ),
          'Wednesday 9 December: 8,420 steps',
        );
      },
    );

    test(
      'formatWeekTotals and formatWeekCaloriesCopy handle singular/plural and missing calories',
      () {
        expect(formatWeekMinutesSummary(90, 3), '90 minutes in 3 sessions');
        expect(formatWeekMinutesSummary(1, 1), '1 minute in 1 session');
        expect(formatWeekMinutesSummary(0, 0), 'No sessions in these 7 days.');
        expect(formatWeekStepsSummary(24310, 4), '24,310 steps over 4 days');
        expect(formatWeekStepsSummary(1, 1), '1 step over 1 day');
        expect(formatWeekStepsSummary(0, 1), '0 steps over 1 day');
        expect(formatWeekStepsSummary(0, 0), 'No steps typed in.');
        expect(
          formatWeekCaloriesCopy(
            caloriesTotal: 420,
            sessionCount: 2,
            cardioAddsToBudget: false,
          ),
          "Calories burned: 420 kcal (from the 2 sessions where you entered them). This doesn't change your food allowance.",
        );
        expect(
          formatWeekCaloriesCopy(
            caloriesTotal: 200,
            sessionCount: 1,
            cardioAddsToBudget: false,
          ),
          "Calories burned: 200 kcal (from the 1 session where you entered them). This doesn't change your food allowance.",
        );
        expect(
          formatWeekCaloriesCopy(
            caloriesTotal: 420,
            sessionCount: 2,
            cardioAddsToBudget: true,
          ),
          "Calories burned: 420 kcal (from the 2 sessions where you entered them). They raise that day's calorie budget.",
        );
        expect(
          formatWeekCaloriesCopy(
            caloriesTotal: 200,
            sessionCount: 1,
            cardioAddsToBudget: null,
          ),
          'Calories burned: 200 kcal (from the 1 session where you entered them).',
        );
        expect(
          formatWeekCaloriesCopy(caloriesTotal: 420, sessionCount: 2),
          'Calories burned: 420 kcal (from the 2 sessions where you entered them).',
        );
        expect(
          formatWeekCaloriesCopy(caloriesTotal: 0, sessionCount: 0),
          isNull,
        );
      },
    );

    test(
      'validateSteps accepts valid thousands commas and rejects malformed commas',
      () {
        expect(validateSteps('8,420'), isNull);
        expect(validateSteps('100,000'), isNull);
        expect(validateSteps('0'), isNull);
        expect(validateSteps('84,20'), isNotNull);
        expect(validateSteps('8,42'), isNotNull);
        expect(validateSteps('100,001'), isNotNull);
        expect(validateSteps(',8420'), isNotNull);
        expect(validateSteps('8420,'), isNotNull);
        expect(parseStepsInput('8,420'), 8420);
        expect(parseStepsInput('100,000'), 100000);
        expect(parseStepsInput('84,20'), isNull);
        expect(parseStepsInput('8,42'), isNull);
      },
    );

    test(
      'recentCardioWindowStart, formatForDayLabel and formatStepsForDayLabel handle dates and copy',
      () {
        final today = DateTime(2026, 12, 14);
        expect(recentCardioWindowDays, 30);
        expect(recentCardioWindowStart(today), DateTime(2026, 11, 15));
        expect(formatForDayLabel(today, today), 'For today');
        expect(
          formatForDayLabel(DateTime(2026, 12, 13), today),
          'For yesterday',
        );
        expect(
          formatForDayLabel(DateTime(2026, 12, 10), today),
          'For Thursday 10 December',
        );
        expect(formatStepsForDayLabel(today, today), 'Steps for today');
        expect(
          formatStepsForDayLabel(DateTime(2026, 12, 13), today),
          'Steps for yesterday',
        );
        expect(
          formatStepsForDayLabel(DateTime(2026, 12, 10), today),
          'Steps for Thursday 10 December',
        );
      },
    );
  });
}
