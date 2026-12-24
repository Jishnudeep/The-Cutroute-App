import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/workouts/training_progress_logic.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:flutter_test/flutter_test.dart';

WorkoutWeekStats _week(
  String monday, {
  double volumeKg = 0,
  int sets = 0,
  int minutes = 0,
  int sessions = 0,
}) => WorkoutWeekStats(
  weekStart: DateTime.parse(monday),
  volumeKg: volumeKg,
  sets: sets,
  minutes: minutes,
  sessions: sessions,
);

StepDay _steps(String date, int count) => StepDay(
  id: 's-$date',
  userId: 'u',
  stepCount: count,
  date: date,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
);

CardioSession _cardio(String date, int minutes) => CardioSession(
  id: 'c-$date-$minutes',
  userId: 'u',
  activityType: CardioType.running,
  intensity: CardioIntensity.moderate,
  durationMinutes: minutes,
  date: date,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
);

void main() {
  group('hero week comparison and formatting', () {
    test('compares last full week against week before', () {
      expect(
        formatVolumeComparisonSubtitle(
          lastFull: _week('2026-12-14', volumeKg: 33500, sessions: 4),
          weekBefore: _week('2026-12-07', volumeKg: 31900, sessions: 4),
        ),
        'lifted last week, up 5% on the week before',
      );
      expect(
        formatVolumeComparisonSubtitle(
          lastFull: _week('2026-12-14', volumeKg: 9700, sessions: 3),
          weekBefore: _week('2026-12-07', volumeKg: 10000, sessions: 3),
        ),
        'lifted last week, down 3% on the week before',
      );
      expect(
        formatVolumeComparisonSubtitle(
          lastFull: _week('2026-12-14', volumeKg: 10000, sessions: 3),
          weekBefore: _week('2026-12-07', volumeKg: 10000, sessions: 3),
        ),
        'lifted last week, the same as the week before',
      );
      expect(
        formatVolumeComparisonSubtitle(
          lastFull: _week('2026-12-14', volumeKg: 10000, sessions: 3),
          weekBefore: _week('2026-12-07', volumeKg: 0, sessions: 0),
        ),
        'lifted last week',
      );
      expect(
        formatVolumeComparisonSubtitle(
          lastFull: _week('2026-12-14', volumeKg: 10000, sessions: 3),
          weekBefore: null,
        ),
        'lifted last week',
      );
    });

    test('formats duration in hours and minutes', () {
      expect(formatDurationHoursMinutes(250), '4 h 10 min');
      expect(formatDurationHoursMinutes(60), '1 h');
      expect(formatDurationHoursMinutes(45), '45 min');
      expect(formatDurationHoursMinutes(0), '0 min');
    });

    test('formats compact numbers', () {
      expect(formatCompactNumber(29500), '29.5K');
      expect(formatCompactNumber(30000), '30K');
      expect(formatCompactNumber(33500), '33.5K');
      expect(formatCompactNumber(12000), '12K');
      expect(formatCompactNumber(800), '800');
      expect(formatCompactNumber(0), '0');
    });

    test('formats time axis in hours and average labels in lowercase', () {
      expect(formatWeeklyTotalAxisValue(0, WeeklyTotalMode.time), '0');
      expect(formatWeeklyTotalAxisValue(2, WeeklyTotalMode.time), '2 h');
      expect(formatWeeklyTotalAxisValue(4, WeeklyTotalMode.time), '4 h');
      expect(formatWeeklyTotalAxisValue(1.5, WeeklyTotalMode.time), '1.5 h');

      expect(
        formatWeeklyTotalAverageLabel(26300, WeeklyTotalMode.volume),
        'average 26.3K',
      );
      expect(
        formatWeeklyTotalAverageLabel(70, WeeklyTotalMode.sets),
        'average 70',
      );
      expect(
        formatWeeklyTotalAverageLabel(200, WeeklyTotalMode.time),
        'average 3 h 20 min',
      );
    });
  });

  group('weekly average exclusions', () {
    test(
      'excludes current week and weeks before first workout, keeps post-first zero weeks',
      () {
        final weeks = [
          _week('2026-11-23', volumeKg: 0, sessions: 0), // before first
          _week('2026-11-30', volumeKg: 10000, sessions: 2), // first week
          _week('2026-12-07', volumeKg: 0, sessions: 0), // real zero week
          _week('2026-12-14', volumeKg: 20000, sessions: 3), // last full week
          _week('2026-12-21', volumeKg: 5000, sessions: 1), // current week
        ];
        final avg = computeWeeklyAverage(
          slicedWeeks: weeks,
          mode: WeeklyTotalMode.volume,
          firstWorkoutDate: DateTime(2026, 12, 2), // Wed of 2026-11-30 week
        );
        // Included: 10000, 0, 20000 -> 10000.0
        expect(avg, 10000.0);
      },
    );

    test('returns null when only current week has workouts', () {
      final weeks = [
        _week('2026-12-14', volumeKg: 0, sessions: 0),
        _week('2026-12-21', volumeKg: 5000, sessions: 1),
      ];
      final avg = computeWeeklyAverage(
        slicedWeeks: weeks,
        mode: WeeklyTotalMode.volume,
        firstWorkoutDate: DateTime(2026, 12, 21),
      );
      expect(avg, isNull);
    });
  });

  group('month grid helpers', () {
    test('labels month with year only when not current year', () {
      final today = DateTime(2026, 12, 22);
      expect(formatMonthTitle(DateTime(2026, 12, 1), today), 'December');
      expect(formatMonthTitle(DateTime(2026, 11, 1), today), 'November');
      expect(formatMonthTitle(DateTime(2025, 11, 1), today), 'November 2025');
    });

    test('bounds previous and next navigation', () {
      final today = DateTime(2026, 12, 22);
      final first = DateTime(2025, 11, 18);
      expect(canGoNextMonth(DateTime(2026, 12, 1), today), isFalse);
      expect(canGoNextMonth(DateTime(2026, 11, 1), today), isTrue);
      expect(canGoPreviousMonth(DateTime(2025, 11, 1), first), isFalse);
      expect(canGoPreviousMonth(DateTime(2025, 12, 1), first), isTrue);
      expect(canGoPreviousMonth(DateTime(2026, 12, 1), null), isFalse);
    });

    test('builds Monday-first grid for December 2026', () {
      // Dec 1, 2026 is a Tuesday.
      final cells = buildMonthGridCells(DateTime(2026, 12, 1));
      expect(cells.length % 7, 0);
      expect(cells[0], isNull);
      expect(cells[1], DateTime(2026, 12, 1));
      expect(cells.lastIndexOf(DateTime(2026, 12, 31)), 31);
    });

    test('formats footer singular/plural and past vs current month', () {
      final today = DateTime(2026, 12, 22);
      expect(
        formatMonthFooter(
          displayedMonth: DateTime(2026, 12, 1),
          today: today,
          trainedCount: 1,
        ),
        'Trained 1 day this month. Tap a day to see the workout.',
      );
      expect(
        formatMonthFooter(
          displayedMonth: DateTime(2026, 12, 1),
          today: today,
          trainedCount: 12,
        ),
        'Trained 12 days this month. Tap a day to see the workout.',
      );
      expect(
        formatMonthFooter(
          displayedMonth: DateTime(2026, 11, 1),
          today: today,
          trainedCount: 12,
        ),
        'Trained 12 days in November.',
      );
      expect(
        formatMonthFooter(
          displayedMonth: DateTime(2025, 11, 1),
          today: today,
          trainedCount: 3,
        ),
        'Trained 3 days in November 2025.',
      );
    });
  });

  group('steps and cardio weekly slots', () {
    test(
      'leaves empty weeks as null gaps and averages only logged step days',
      () {
        final today = DateTime(2026, 12, 22); // Tuesday
        final slots = buildWeeklyStepsSlots(
          steps: [
            _steps('2026-12-14', 8000),
            _steps('2026-12-16', 10000), // avg = 9000 (not divided by 7!)
            _steps('2026-12-21', 6000),
          ],
          today: today,
          range: TrainingRange.fourWeeks,
        );
        expect(slots, hasLength(4));
        expect(slots[0].value, isNull);
        expect(slots[1].value, isNull);
        expect(slots[2].value, 9000.0);
        expect(slots[2].highlighted, isTrue);
        expect(slots[3].value, 6000.0);
        expect(slots[3].highlighted, isFalse);
      },
    );

    test('sums cardio minutes per week and keeps gaps null', () {
      final today = DateTime(2026, 12, 22);
      final slots = buildWeeklyCardioSlots(
        sessions: [
          _cardio('2026-12-14', 40),
          _cardio('2026-12-18', 50),
          _cardio('2026-12-22', 25),
        ],
        today: today,
        range: TrainingRange.fourWeeks,
      );
      expect(slots, hasLength(4));
      expect(slots[0].value, isNull);
      expect(slots[1].value, isNull);
      expect(slots[2].value, 90.0);
      expect(slots[2].highlighted, isTrue);
      expect(slots[3].value, 25.0);
    });

    test('trainingHistoryQueryDays covers 52 whole Monday-Sunday weeks', () {
      // Monday -> 51*7 + 1 = 358; Sunday -> 51*7 + 7 = 364.
      expect(trainingHistoryQueryDays(DateTime(2026, 12, 21)), 358);
      expect(trainingHistoryQueryDays(DateTime(2026, 12, 27)), 364);
    });

    test('rolls over cleanly on Monday midnight', () {
      final sundayNight = DateTime(2026, 12, 20, 23, 59);
      final mondayMorning = DateTime(2026, 12, 21, 0, 1);
      expect(weekStartMonday(sundayNight), DateTime(2026, 12, 14));
      expect(weekStartMonday(mondayMorning), DateTime(2026, 12, 21));
    });
  });

  group('muscle display helpers', () {
    test('uses app muscle labels and handles null average', () {
      expect(formatMuscleLabel('rear_delts'), 'Rear delts');
      expect(formatMuscleLabel('quads'), 'Quads');
      expect(
        buildMuscleRowSemanticLabel(
          muscleGroup: 'quads',
          sets7d: 14,
          avgSets4w: 13.5,
        ),
        'Quads, 14 sets, usually 13.5',
      );
      expect(
        buildMuscleRowSemanticLabel(
          muscleGroup: 'chest',
          sets7d: 1,
          avgSets4w: null,
        ),
        'Chest, 1 set',
      );
    });
  });
}
