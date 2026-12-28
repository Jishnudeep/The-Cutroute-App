import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/lifts/lift_logic.dart';
import 'package:cutroute/features/lifts/lift_models.dart';

LiftHistoryPoint _pt({
  required String id,
  required String date,
  required double topWeight,
  required int topReps,
  required double est1rm,
  required double volume,
  bool isPr = false,
  List<LiftSet>? sets,
}) {
  return LiftHistoryPoint(
    sessionId: id,
    localDateWire: date,
    localDate: DateTime.parse(date),
    topWeightKg: topWeight,
    topReps: topReps,
    est1rmKg: est1rm,
    volumeKg: volume,
    isPr: isPr,
    sets: sets ?? [LiftSet(setNumber: 1, reps: topReps, weightKg: topWeight)],
  );
}

void main() {
  group('filterPointsByRange', () {
    final today = DateTime(2026, 12, 15);
    final points = [
      _pt(
        id: 'p-366',
        date: '2025-12-14',
        topWeight: 60,
        topReps: 8,
        est1rm: 76,
        volume: 1000,
      ),
      _pt(
        id: 'p-365',
        date: '2025-12-15',
        topWeight: 65,
        topReps: 8,
        est1rm: 82,
        volume: 1200,
      ),
      _pt(
        id: 'p-85',
        date: '2026-09-21',
        topWeight: 70,
        topReps: 8,
        est1rm: 88,
        volume: 1500,
      ),
      _pt(
        id: 'p-84',
        date: '2026-09-22',
        topWeight: 72.5,
        topReps: 8,
        est1rm: 91,
        volume: 1600,
      ),
      _pt(
        id: 'p-29',
        date: '2026-11-16',
        topWeight: 75,
        topReps: 8,
        est1rm: 95,
        volume: 1800,
      ),
      _pt(
        id: 'p-28',
        date: '2026-11-17',
        topWeight: 77.5,
        topReps: 8,
        est1rm: 98,
        volume: 1900,
      ),
      _pt(
        id: 'p-0',
        date: '2026-12-15',
        topWeight: 80,
        topReps: 8,
        est1rm: 101,
        volume: 2320,
      ),
    ];

    test('4 weeks includes exactly 28 calendar days back', () {
      final res = filterPointsByRange(points, LiftRange.fourWeeks, today);
      expect(res.map((p) => p.sessionId), ['p-28', 'p-0']);
    });

    test('12 weeks includes exactly 84 calendar days back', () {
      final res = filterPointsByRange(points, LiftRange.twelveWeeks, today);
      expect(res.map((p) => p.sessionId), ['p-84', 'p-29', 'p-28', 'p-0']);
    });

    test('1 year includes exactly 365 calendar days back', () {
      final res = filterPointsByRange(points, LiftRange.oneYear, today);
      expect(res.map((p) => p.sessionId), [
        'p-365',
        'p-85',
        'p-84',
        'p-29',
        'p-28',
        'p-0',
      ]);
    });
  });

  group('formatWeight and formatVolume', () {
    test('strips trailing .0 and keeps decimals', () {
      expect(formatWeight(80.0), '80');
      expect(formatWeight(82.5), '82.5');
      expect(formatWeight(82.25), '82.25');
      expect(formatWeight(0.0), '0');
    });

    test('formats volume as whole kg with commas', () {
      expect(formatVolume(2320.0), '2,320');
      expect(formatVolume(2247.6), '2,248');
      expect(formatVolume(812.0), '812');
    });
  });

  group('formatSetGroups', () {
    test('same weight collapses into one list', () {
      const sets = [
        LiftSet(setNumber: 1, reps: 8, weightKg: 80),
        LiftSet(setNumber: 2, reps: 8, weightKg: 80),
        LiftSet(setNumber: 3, reps: 7, weightKg: 80),
        LiftSet(setNumber: 4, reps: 6, weightKg: 80),
      ];
      expect(formatSetGroups(sets, isBodyweight: false), '80 kg × 8, 8, 7, 6');
    });

    test('different weights group neighbours', () {
      const sets = [
        LiftSet(setNumber: 1, reps: 8, weightKg: 80),
        LiftSet(setNumber: 2, reps: 8, weightKg: 80),
        LiftSet(setNumber: 3, reps: 7, weightKg: 75),
        LiftSet(setNumber: 4, reps: 6, weightKg: 80),
      ];
      expect(
        formatSetGroups(sets, isBodyweight: false),
        '80 kg × 8, 8; 75 kg × 7; 80 kg × 6',
      );
    });

    test('bodyweight formats reps without 0 kg', () {
      const sets = [
        LiftSet(setNumber: 1, reps: 12, weightKg: 0),
        LiftSet(setNumber: 2, reps: 10, weightKg: 0),
        LiftSet(setNumber: 3, reps: 8, weightKg: 0),
      ];
      expect(formatSetGroups(sets, isBodyweight: true), '12, 10, 8 reps');
    });

    test('single bodyweight rep uses singular', () {
      const sets = [LiftSet(setNumber: 1, reps: 1, weightKg: 0)];
      expect(formatSetGroups(sets, isBodyweight: true), '1 rep');
    });
  });

  group('formatSetGroups with drops', () {
    // `~` stands for the non-breaking space inside a dropset.
    String nb(String text) => text.replaceAll('~', '\u00a0');

    test('a set with drops stands on its own between plain sets', () {
      const sets = [
        LiftSet(setNumber: 1, reps: 8, weightKg: 80),
        LiftSet(setNumber: 2, reps: 8, weightKg: 80),
        LiftSet(setNumber: 3, reps: 8, weightKg: 100),
        LiftSet(setNumber: 3, dropIndex: 1, reps: 6, weightKg: 80),
        LiftSet(setNumber: 3, dropIndex: 2, reps: 6, weightKg: 60),
        LiftSet(setNumber: 4, reps: 7, weightKg: 75),
      ];
      expect(
        formatSetGroups(sets, isBodyweight: false),
        nb('80 kg × 8, 8; 100~kg~×~8 →~80~kg~×~6 →~60~kg~×~6; 75 kg × 7'),
      );
      expect(
        formatSetGroupsSpoken(sets, isBodyweight: false),
        '80 kg × 8, 8; 100 kilograms times 8, drop to 80 kilograms times 6, '
        'drop to 60 kilograms times 6; 75 kg × 7',
      );
    });

    test('plain sets never merge across a dropset of the same weight', () {
      const sets = [
        LiftSet(setNumber: 1, reps: 8, weightKg: 80),
        LiftSet(setNumber: 2, reps: 8, weightKg: 80),
        LiftSet(setNumber: 2, dropIndex: 1, reps: 6, weightKg: 60),
        LiftSet(setNumber: 3, reps: 7, weightKg: 80),
      ];
      expect(
        formatSetGroups(sets, isBodyweight: false),
        nb('80 kg × 8; 80~kg~×~8 →~60~kg~×~6; 80 kg × 7'),
      );
    });

    test('one drop with decimals', () {
      const sets = [
        LiftSet(setNumber: 1, reps: 8, weightKg: 82.5),
        LiftSet(setNumber: 1, dropIndex: 1, reps: 6, weightKg: 67.5),
      ];
      expect(
        formatSetGroups(sets, isBodyweight: false),
        nb('82.5~kg~×~8 →~67.5~kg~×~6'),
      );
    });

    test('bodyweight keeps one reps list', () {
      const sets = [
        LiftSet(setNumber: 1, reps: 12, weightKg: 0),
        LiftSet(setNumber: 2, reps: 10, weightKg: 0),
        LiftSet(setNumber: 2, dropIndex: 1, reps: 6, weightKg: 0),
        LiftSet(setNumber: 3, reps: 8, weightKg: 0),
      ];
      expect(
        formatSetGroups(sets, isBodyweight: true),
        nb('12, 10 →~6, 8 reps'),
      );
      expect(
        formatSetGroupsSpoken(sets, isBodyweight: true),
        '12, 10, drop to 6, 8 reps',
      );
    });

    test('spoken text without drops is the written text', () {
      const sets = [
        LiftSet(setNumber: 1, reps: 8, weightKg: 80),
        LiftSet(setNumber: 2, reps: 7, weightKg: 75),
      ];
      expect(
        formatSetGroupsSpoken(sets, isBodyweight: false),
        formatSetGroups(sets, isBodyweight: false),
      );
    });
  });

  group('isBodyweightHistory', () {
    test('true only when every set is 0 kg', () {
      final bw = [
        _pt(
          id: '1',
          date: '2026-12-01',
          topWeight: 0,
          topReps: 10,
          est1rm: 0,
          volume: 0,
        ),
        _pt(
          id: '2',
          date: '2026-12-08',
          topWeight: 0,
          topReps: 12,
          est1rm: 0,
          volume: 0,
        ),
      ];
      expect(isBodyweightHistory(bw), isTrue);

      final mixed = [
        _pt(
          id: '1',
          date: '2026-12-01',
          topWeight: 0,
          topReps: 10,
          est1rm: 0,
          volume: 0,
        ),
        _pt(
          id: '2',
          date: '2026-12-08',
          topWeight: 10,
          topReps: 8,
          est1rm: 12.67,
          volume: 80,
          sets: const [
            LiftSet(setNumber: 1, reps: 10, weightKg: 0),
            LiftSet(setNumber: 2, reps: 8, weightKg: 10),
          ],
        ),
      ];
      expect(isBodyweightHistory(mixed), isFalse);
    });
  });

  group('summarizeLiftRange', () {
    final today = DateTime(2026, 12, 15);

    test('best is latest and beats first by >= 1 kg across multiple weeks', () {
      final pts = [
        _pt(
          id: '1',
          date: '2026-10-06',
          topWeight: 70,
          topReps: 8,
          est1rm: 88,
          volume: 2000,
        ),
        _pt(
          id: '2',
          date: '2026-12-15',
          topWeight: 80,
          topReps: 8,
          est1rm: 101,
          volume: 2320,
          isPr: true,
        ),
      ];
      final summary = summarizeLiftRange(pts, today);
      expect(summary.isBodyweight, isFalse);
      expect(summary.bestEst1rmWholeKg, 101);
      expect(
        summary.leadSubtitle,
        'estimated one-rep max, up 13 kg in 10 weeks',
      );
      expect(summary.heaviestWeightKg, 80);
      expect(summary.mostVolumeKg, 2320);
      expect(summary.sessionCount, 2);
    });

    test('uses singular "1 week" when 7..13 days apart', () {
      final pts = [
        _pt(
          id: '1',
          date: '2026-12-08',
          topWeight: 75,
          topReps: 8,
          est1rm: 95,
          volume: 1800,
        ),
        _pt(
          id: '2',
          date: '2026-12-15',
          topWeight: 80,
          topReps: 8,
          est1rm: 101,
          volume: 2320,
          isPr: true,
        ),
      ];
      final summary = summarizeLiftRange(pts, today);
      expect(summary.leadSubtitle, 'estimated one-rep max, up 6 kg in 1 week');
    });

    test('drops "in ..." when under one week apart', () {
      final pts = [
        _pt(
          id: '1',
          date: '2026-12-12',
          topWeight: 75,
          topReps: 8,
          est1rm: 95,
          volume: 1800,
        ),
        _pt(
          id: '2',
          date: '2026-12-15',
          topWeight: 80,
          topReps: 8,
          est1rm: 101,
          volume: 2320,
          isPr: true,
        ),
      ];
      final summary = summarizeLiftRange(pts, today);
      expect(summary.leadSubtitle, 'estimated one-rep max, up 6 kg');
    });

    test('says "on 1 Dec" when best is not the latest session', () {
      final pts = [
        _pt(
          id: '1',
          date: '2026-11-24',
          topWeight: 75,
          topReps: 8,
          est1rm: 95,
          volume: 1800,
        ),
        _pt(
          id: '2',
          date: '2026-12-01',
          topWeight: 85,
          topReps: 8,
          est1rm: 108,
          volume: 2400,
          isPr: true,
        ),
        _pt(
          id: '3',
          date: '2026-12-15',
          topWeight: 80,
          topReps: 8,
          est1rm: 101,
          volume: 2320,
        ),
      ];
      final summary = summarizeLiftRange(pts, today);
      expect(summary.bestEst1rmWholeKg, 108);
      expect(summary.leadSubtitle, 'best estimated one-rep max, on 1 Dec');
    });

    test(
      'says plain "best estimated one-rep max" for single session or flat trend',
      () {
        final single = [
          _pt(
            id: '1',
            date: '2026-12-15',
            topWeight: 80,
            topReps: 8,
            est1rm: 101,
            volume: 2320,
          ),
        ];
        expect(
          summarizeLiftRange(single, today).leadSubtitle,
          'best estimated one-rep max',
        );

        final flat = [
          _pt(
            id: '1',
            date: '2026-12-01',
            topWeight: 80,
            topReps: 8,
            est1rm: 101,
            volume: 2000,
          ),
          _pt(
            id: '2',
            date: '2026-12-15',
            topWeight: 80,
            topReps: 8,
            est1rm: 101.4,
            volume: 2000,
          ),
        ];
        expect(
          summarizeLiftRange(flat, today).leadSubtitle,
          'best estimated one-rep max',
        );
      },
    );

    test('summarizes bodyweight sessions by reps', () {
      final bw = [
        _pt(
          id: '1',
          date: '2026-12-01',
          topWeight: 0,
          topReps: 10,
          est1rm: 0,
          volume: 0,
          sets: const [
            LiftSet(setNumber: 1, reps: 10, weightKg: 0),
            LiftSet(setNumber: 2, reps: 8, weightKg: 0),
          ],
        ),
        _pt(
          id: '2',
          date: '2026-12-15',
          topWeight: 0,
          topReps: 12,
          est1rm: 0,
          volume: 0,
          sets: const [
            LiftSet(setNumber: 1, reps: 12, weightKg: 0),
            LiftSet(setNumber: 2, reps: 10, weightKg: 0),
            LiftSet(setNumber: 3, reps: 8, weightKg: 0),
          ],
        ),
      ];
      final summary = summarizeLiftRange(bw, today);
      expect(summary.isBodyweight, isTrue);
      expect(summary.mostRepsInSet, 12);
      expect(summary.mostRepsInSession, 30);
      expect(summary.sessionCount, 2);
    });

    test('formats day/month with year when not in current year', () {
      expect(formatDayMonth(DateTime(2026, 12, 15), today), '15 Dec');
      expect(formatDayMonth(DateTime(2025, 12, 15), today), '15 Dec 2025');
    });
  });
}
