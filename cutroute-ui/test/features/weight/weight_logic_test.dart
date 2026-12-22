import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/weight/weight_logic.dart';
import 'package:cutroute/features/weight/weight_models.dart';

WeightTrend _trend({
  List<WeightTrendPoint> points = const [],
  double? trendKg,
  double? latestWeightKg,
  DateTime? latestDate,
  bool stale = false,
  double? average7dKg,
  double? weeklyRateKg,
  List<WeightChange> changes = const [],
  double? targetWeightKg,
  double? toTargetKg,
  bool targetReached = false,
  WeightPace? pace,
  WeightProjection projection = const WeightProjection(),
}) {
  return WeightTrend(
    points: points,
    trendKg: trendKg,
    latestWeightKg: latestWeightKg,
    latestDate: latestDate,
    stale: stale,
    average7dKg: average7dKg,
    weeklyRateKg: weeklyRateKg,
    changes: changes,
    targetWeightKg: targetWeightKg,
    toTargetKg: toTargetKg,
    targetReached: targetReached,
    pace: pace,
    projection: projection,
  );
}

void main() {
  final today = DateTime(2026, 12, 22);

  group('roundWeightKg & formatWeightKg', () {
    test('strips float dust to one decimal', () {
      expect(roundWeightKg(82.60000000001), 82.6);
      expect(roundWeightKg(82.3 + 0.1), 82.4);
      expect(formatWeightKg(82.0), '82.0 kg');
      expect(formatWeightKg(82.4), '82.4 kg');
    });

    test('formatTargetWeight drops trailing .0', () {
      expect(formatTargetWeight(78.0), '78');
      expect(formatTargetWeight(78.5), '78.5');
    });
  });

  group('formatHeroTrendSubtitle', () {
    test('formats down, up, holding steady, and missing rate', () {
      expect(formatHeroTrendSubtitle(-0.5), 'trend weight, down 0.5 kg a week');
      expect(formatHeroTrendSubtitle(0.3), 'trend weight, up 0.3 kg a week');
      expect(formatHeroTrendSubtitle(0.04), 'trend weight, holding steady');
      expect(formatHeroTrendSubtitle(-0.04), 'trend weight, holding steady');
      expect(formatHeroTrendSubtitle(0.0), 'trend weight, holding steady');
      expect(formatHeroTrendSubtitle(null), 'trend weight');
    });
  });

  group('formatWeighInRelativeDay & formatWeighInRowDate', () {
    test(
      'formats today, yesterday, other day this year, and previous year',
      () {
        expect(
          formatWeighInRelativeDay(DateTime(2026, 12, 22), today),
          'today',
        );
        expect(
          formatWeighInRelativeDay(DateTime(2026, 12, 21), today),
          'yesterday',
        );
        expect(
          formatWeighInRelativeDay(DateTime(2026, 12, 18), today),
          'on 18 Dec',
        );
        expect(
          formatWeighInRelativeDay(DateTime(2025, 12, 18), today),
          'on 18 Dec 2025',
        );
      },
    );

    test('formats history row date with year only when different year', () {
      expect(formatWeighInRowDate(DateTime(2026, 12, 22), today), 'Tue 22 Dec');
      expect(
        formatWeighInRowDate(DateTime(2025, 12, 22), today),
        'Mon 22 Dec 2025',
      );
    });

    test('formats projected month and year', () {
      expect(formatMonthYear(DateTime(2027, 2, 19)), 'Feb 2027');
    });
  });

  group('formatSignedWeightChange', () {
    test('uses U+2212 minus, plus, and unsigned 0.0 kg', () {
      expect(formatSignedWeightChange(-0.5), '\u22120.5 kg');
      expect(formatSignedWeightChange(0.3), '+0.3 kg');
      expect(formatSignedWeightChange(0.0), '0.0 kg');
      expect(formatSignedWeightChange(-0.02), '0.0 kg');
    });
  });

  group('formatProjectionReason', () {
    test('handles singular and plural for need_weigh_ins and need_days', () {
      expect(
        formatProjectionReason(
          _trend(
            projection: const WeightProjection(
              reason: WeightProjectionReason.needWeighIns,
              weighInsNeeded: 2,
            ),
          ),
          today,
        ),
        '2 more weigh-ins to project a date',
      );
      expect(
        formatProjectionReason(
          _trend(
            projection: const WeightProjection(
              reason: WeightProjectionReason.needWeighIns,
              weighInsNeeded: 1,
            ),
          ),
          today,
        ),
        '1 more weigh-in to project a date',
      );
      expect(
        formatProjectionReason(
          _trend(
            projection: const WeightProjection(
              reason: WeightProjectionReason.needDays,
              daysNeeded: 3,
            ),
          ),
          today,
        ),
        '3 more days of weigh-ins to project a date',
      );
      expect(
        formatProjectionReason(
          _trend(
            projection: const WeightProjection(
              reason: WeightProjectionReason.needDays,
              daysNeeded: 1,
            ),
          ),
          today,
        ),
        '1 more day of weigh-ins to project a date',
      );
    });

    test('handles not_heading, too_far, no_target, stale, and reached', () {
      expect(
        formatProjectionReason(
          _trend(
            projection: const WeightProjection(
              reason: WeightProjectionReason.notHeading,
            ),
          ),
          today,
        ),
        "No date while the trend isn't moving toward your target",
      );
      expect(
        formatProjectionReason(
          _trend(
            projection: const WeightProjection(
              reason: WeightProjectionReason.tooFar,
            ),
          ),
          today,
        ),
        'At this pace your target is more than 2 years away',
      );
      expect(
        formatProjectionReason(
          _trend(
            projection: const WeightProjection(
              reason: WeightProjectionReason.noTarget,
            ),
          ),
          today,
        ),
        'Add a target weight to see a date',
      );
      expect(
        formatProjectionReason(
          _trend(
            stale: true,
            latestDate: DateTime(2026, 12, 1),
            projection: const WeightProjection(
              reason: WeightProjectionReason.stale,
            ),
          ),
          today,
        ),
        'Your last weigh-in was 3 weeks ago. Weigh in to update your trend',
      );
      expect(
        formatProjectionReason(
          _trend(
            targetReached: true,
            projection: const WeightProjection(
              reason: WeightProjectionReason.reached,
            ),
          ),
          today,
        ),
        isNull,
      );
    });
  });

  group('filterWeightPoints', () {
    test('filters 30 days, 90 days, and all using inclusive calendar days', () {
      // For today = 2026-12-22:
      // 30-day window = 2026-11-23..2026-12-22 (30 days inclusive; 11-22 excluded).
      // 90-day window = 2026-09-24..2026-12-22 (90 days inclusive; 09-23 excluded).
      final points = [
        WeightTrendPoint(date: DateTime(2026, 1, 1), weightKg: 90, trendKg: 90),
        WeightTrendPoint(
          date: DateTime(2026, 9, 23),
          weightKg: 88,
          trendKg: 88,
        ),
        WeightTrendPoint(
          date: DateTime(2026, 9, 24),
          weightKg: 87.9,
          trendKg: 87.9,
        ),
        WeightTrendPoint(
          date: DateTime(2026, 11, 22),
          weightKg: 84.1,
          trendKg: 84.1,
        ),
        WeightTrendPoint(
          date: DateTime(2026, 11, 23),
          weightKg: 84,
          trendKg: 84,
        ),
        WeightTrendPoint(
          date: DateTime(2026, 12, 22),
          weightKg: 82.4,
          trendKg: 82.7,
        ),
      ];

      expect(
        filterWeightPoints(
          points,
          WeightRange.days30,
          today,
        ).map((p) => p.date).toList(),
        [DateTime(2026, 11, 23), DateTime(2026, 12, 22)],
      );
      expect(
        filterWeightPoints(
          points,
          WeightRange.days90,
          today,
        ).map((p) => p.date).toList(),
        [
          DateTime(2026, 9, 24),
          DateTime(2026, 11, 22),
          DateTime(2026, 11, 23),
          DateTime(2026, 12, 22),
        ],
      );
      expect(filterWeightPoints(points, WeightRange.all, today).length, 6);
    });
  });

  group('isTargetVisibleOnChart', () {
    test(
      'includes target within 8 kg of plotted values and excludes farther',
      () {
        final points = [
          WeightTrendPoint(
            date: DateTime(2026, 12, 20),
            weightKg: 82.4,
            trendKg: 82.7,
          ),
          WeightTrendPoint(
            date: DateTime(2026, 12, 22),
            weightKg: 83.0,
            trendKg: 82.8,
          ),
        ];
        expect(isTargetVisibleOnChart(points, 78.0), isTrue);
        expect(isTargetVisibleOnChart(points, 74.4), isTrue);
        expect(isTargetVisibleOnChart(points, 74.3), isFalse);
        expect(isTargetVisibleOnChart(points, 60.0), isFalse);
        expect(isTargetVisibleOnChart(points, null), isFalse);
      },
    );
  });

  group('formatReplaceTodayMessage', () {
    test('distinguishes morning before noon vs afternoon/evening', () {
      final morning = WeightLogEntry(
        id: '1',
        weightKg: 82.6,
        date: today,
        createdAt: DateTime(2026, 12, 22, 8, 15),
        updatedAt: DateTime(2026, 12, 22, 8, 15),
      );
      final afternoon = WeightLogEntry(
        id: '2',
        weightKg: 82.6,
        date: today,
        createdAt: DateTime(2026, 12, 22, 12, 0),
        updatedAt: DateTime(2026, 12, 22, 12, 0),
      );
      final yesterday = WeightLogEntry(
        id: '3',
        weightKg: 82.6,
        date: DateTime(2026, 12, 21),
        createdAt: DateTime(2026, 12, 21, 8, 0),
        updatedAt: DateTime(2026, 12, 21, 8, 0),
      );

      expect(
        formatReplaceTodayMessage(latest: morning, today: today),
        "Replaces this morning's 82.6 kg",
      );
      expect(
        formatReplaceTodayMessage(latest: afternoon, today: today),
        "Replaces today's 82.6 kg",
      );
      expect(
        formatReplaceTodayMessage(latest: yesterday, today: today),
        isNull,
      );
    });
  });

  group('buildWeightChartSemanticLabel', () {
    test(
      'includes range, weigh-in count, first/latest trend, rate, and target',
      () {
        final points = [
          WeightTrendPoint(
            date: DateTime(2026, 9, 24),
            weightKg: 89.0,
            trendKg: 88.9,
          ),
          WeightTrendPoint(
            date: DateTime(2026, 12, 22),
            weightKg: 82.4,
            trendKg: 82.7,
          ),
        ];
        final label = buildWeightChartSemanticLabel(
          range: WeightRange.days90,
          points: points,
          weeklyRateKg: -0.5,
          targetWeightKg: 78.0,
        );
        expect(label, contains('90 days'));
        expect(label, contains('2 weigh-ins'));
        expect(label, contains('88.9 kg'));
        expect(label, contains('82.7 kg'));
        expect(label, contains('down 0.5 kg a week'));
        expect(label, contains('78 kg'));
      },
    );
  });
}
