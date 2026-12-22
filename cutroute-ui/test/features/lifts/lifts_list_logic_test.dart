import 'package:cutroute/features/lifts/lift_models.dart';
import 'package:cutroute/features/lifts/lifts_list_logic.dart';
import 'package:cutroute/features/workouts/training_progress_logic.dart';
import 'package:flutter_test/flutter_test.dart';

LiftListPoint _pt(String date, double weight, int reps) => LiftListPoint(
  sessionId: 's-$date',
  localDate: DateTime.parse(date),
  topWeightKg: weight,
  topReps: reps,
);

void main() {
  final today = DateTime(2026, 12, 22);

  test('weighted lift formats up, down, same, single, and none in range', () {
    final up = LiftListItem(
      exerciseId: 'ex-bench',
      name: 'Bench press',
      muscleGroup: 'chest',
      bodyweight: false,
      points: [_pt('2026-10-13', 70, 8), _pt('2026-12-22', 80, 6)],
    );
    final upSummary = summarizeLiftListItem(
      up,
      TrainingRange.twelveWeeks,
      today,
    );
    expect(upSummary.valueLabel, '80 kg');
    expect(upSummary.changeLabel, 'up 10 kg in 10 weeks');
    expect(upSummary.hasSparkline, isTrue);
    expect(upSummary.semanticLabel, 'Bench press, 80 kg, up 10 kg in 10 weeks');

    final down = LiftListItem(
      exerciseId: 'ex-row',
      name: 'Barbell row',
      muscleGroup: 'back',
      bodyweight: false,
      points: [_pt('2026-12-13', 72.5, 8), _pt('2026-12-22', 70, 8)],
    );
    final downSummary = summarizeLiftListItem(
      down,
      TrainingRange.fourWeeks,
      today,
    );
    expect(downSummary.valueLabel, '70 kg');
    expect(downSummary.changeLabel, 'down 2.5 kg in 9 days');

    final same = LiftListItem(
      exerciseId: 'ex-ohp',
      name: 'Overhead press',
      muscleGroup: 'shoulders',
      bodyweight: false,
      points: [_pt('2026-11-10', 47.5, 6), _pt('2026-12-22', 47.5, 8)],
    );
    expect(
      summarizeLiftListItem(same, TrainingRange.twelveWeeks, today).changeLabel,
      'same weight over 6 weeks',
    );

    final single = LiftListItem(
      exerciseId: 'ex-curl',
      name: 'Leg curl',
      muscleGroup: 'hamstrings',
      bodyweight: false,
      points: [_pt('2026-12-10', 50, 10)],
    );
    final singleSummary = summarizeLiftListItem(
      single,
      TrainingRange.twelveWeeks,
      today,
    );
    expect(singleSummary.changeLabel, '1 session in these 12 weeks');
    expect(singleSummary.hasSparkline, isFalse);

    final old = LiftListItem(
      exerciseId: 'ex-old',
      name: 'Dip',
      muscleGroup: 'chest',
      bodyweight: false,
      points: [_pt('2026-10-01', 20, 8)],
    );
    final oldSummary = summarizeLiftListItem(
      old,
      TrainingRange.fourWeeks,
      today,
    );
    expect(oldSummary.valueLabel, '20 kg');
    expect(oldSummary.changeLabel, 'Not done in these 4 weeks');
    expect(oldSummary.hasSparkline, isFalse);

    expect(
      summarizeLiftListItem(old, TrainingRange.oneYear, today).changeLabel,
      '1 session in this year',
    );
    final veryOld = LiftListItem(
      exerciseId: 'ex-vold',
      name: 'Shrug',
      muscleGroup: 'traps',
      bodyweight: false,
      points: [_pt('2025-05-01', 60, 12)],
    );
    expect(
      summarizeLiftListItem(veryOld, TrainingRange.oneYear, today).changeLabel,
      'Not done in this year',
    );
  });

  test('bodyweight lift uses top_reps with singular and plural', () {
    final bw = LiftListItem(
      exerciseId: 'ex-pullup',
      name: 'Pull-up',
      muscleGroup: 'lats',
      bodyweight: true,
      points: [_pt('2026-11-10', 0, 9), _pt('2026-12-22', 0, 12)],
    );
    final s = summarizeLiftListItem(bw, TrainingRange.twelveWeeks, today);
    expect(s.valueLabel, '12 reps');
    expect(s.changeLabel, 'up 3 reps in 6 weeks');

    final bwOne = LiftListItem(
      exerciseId: 'ex-mu',
      name: 'Muscle-up',
      muscleGroup: 'lats',
      bodyweight: true,
      points: [_pt('2026-12-10', 0, 2), _pt('2026-12-22', 0, 1)],
    );
    final sOne = summarizeLiftListItem(bwOne, TrainingRange.fourWeeks, today);
    expect(sOne.valueLabel, '1 rep');
    expect(sOne.changeLabel, 'down 1 rep in 12 days');
  });

  test('sparkline x coordinates use day offsets, not list index', () {
    final points = [
      _pt('2026-12-01', 70, 5),
      _pt('2026-12-02', 75, 5),
      _pt('2026-12-11', 80, 5),
    ];
    final coords = sparklineDayOffsets(points);
    expect(coords, [0.0, 1.0, 10.0]);
  });
}
