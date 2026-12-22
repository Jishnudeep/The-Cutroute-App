import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/lifts/lift_models.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_orange_widgets.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/lift_detail_screen.dart';
import 'package:cutroute/screens/past_workout_screen.dart';
import '../test_utils/layout_harness.dart';

class _FakeLiftRepo implements LiftRepository {
  final List<LiftHistoryPoint> points;
  _FakeLiftRepo(this.points);

  @override
  Future<List<LiftHistoryPoint>> history(
    String exerciseId, {
    int limit = 500,
  }) async => points;
}

class _FakeWorkoutRepo implements WorkoutRepository {
  final WorkoutDetail detailData;
  _FakeWorkoutRepo(this.detailData);

  @override
  Future<WorkoutDetail> detail(String id) async => detailData;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final today = DateTime(2026, 12, 15, 19, 0);

  final liftPoints = [
    LiftHistoryPoint(
      sessionId: 's1',
      localDateWire: '2026-10-06',
      localDate: DateTime(2026, 10, 6),
      topWeightKg: 70,
      topReps: 8,
      est1rmKg: 88,
      volumeKg: 2000,
      isPr: false,
      sets: const [
        LiftSet(setNumber: 1, reps: 8, weightKg: 70),
        LiftSet(setNumber: 2, reps: 8, weightKg: 70),
      ],
    ),
    LiftHistoryPoint(
      sessionId: 's2',
      localDateWire: '2026-12-15',
      localDate: DateTime(2026, 12, 15),
      topWeightKg: 80,
      topReps: 8,
      est1rmKg: 101,
      volumeKg: 2320,
      isPr: true,
      sets: const [
        LiftSet(setNumber: 1, reps: 8, weightKg: 80),
        LiftSet(setNumber: 2, reps: 8, weightKg: 80),
        LiftSet(setNumber: 3, reps: 7, weightKg: 80),
        LiftSet(setNumber: 4, reps: 6, weightKg: 80),
      ],
    ),
  ];

  final workoutDetail = WorkoutDetail(
    id: 'w-long',
    routineName: 'Upper Body Strength and Hypertrophy Session',
    startTime: DateTime(2026, 12, 15, 17, 40),
    endTime: DateTime(2026, 12, 15, 18, 42),
    status: 'completed',
    localDate: '2026-12-15',
    durationMinutes: 62,
    effort: 8,
    effortLabel: 'Very Hard',
    privateNote: 'Left shoulder felt tight on the first press sets.',
    recordExerciseIds: const ['ex-1'],
    sets: const [
      WorkoutDetailSet(
        id: '1',
        exerciseId: 'ex-1',
        exerciseName: 'Incline Barbell Bench Press With Pause',
        setNumber: 1,
        reps: 8,
        weightKg: 80,
      ),
      WorkoutDetailSet(
        id: '2',
        exerciseId: 'ex-1',
        exerciseName: 'Incline Barbell Bench Press With Pause',
        setNumber: 2,
        reps: 8,
        weightKg: 77.5,
      ),
    ],
  );

  for (final size in const [(360.0, 640.0), (390.0, 844.0)]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets(
        'LiftDetailScreen holds at ${size.$1.toInt()}x${size.$2.toInt()} @ ${scale}x',
        (tester) async {
          await pumpAtScale(
            tester,
            const LiftDetailScreen(
              exerciseId: 'ex-1',
              exerciseName: 'Incline Barbell Bench Press With Pause',
            ),
            width: size.$1,
            height: size.$2,
            textScale: scale,
            overrides: [
              liftsClockProvider.overrideWithValue(() => today),
              liftRepositoryProvider.overrideWithValue(
                _FakeLiftRepo(liftPoints),
              ),
            ],
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expectMinTapTarget(tester, find.byTooltip('Back'));
          for (final label in const ['4 weeks', '12 weeks', '1 year']) {
            expectMinTapTarget(tester, find.widgetWithText(InkWell, label));
          }
        },
      );

      testWidgets(
        'PastWorkoutScreen holds at ${size.$1.toInt()}x${size.$2.toInt()} @ ${scale}x',
        (tester) async {
          await pumpAtScale(
            tester,
            const PastWorkoutScreen(workoutId: 'w-long'),
            width: size.$1,
            height: size.$2,
            textScale: scale,
            overrides: [
              workoutsClockProvider.overrideWithValue(() => today),
              workoutRepositoryProvider.overrideWithValue(
                _FakeWorkoutRepo(workoutDetail),
              ),
            ],
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expectMinTapTarget(tester, find.byTooltip('Back'));
        },
      );
    }
  }

  testWidgets(
    'past workout hero stats give third column enough room for effort label',
    (tester) async {
      await pumpAtScale(
        tester,
        const PastWorkoutScreen(workoutId: 'w-long'),
        width: 390,
        height: 844,
        overrides: [
          workoutsClockProvider.overrideWithValue(() => today),
          workoutRepositoryProvider.overrideWithValue(
            _FakeWorkoutRepo(workoutDetail),
          ),
        ],
      );
      await tester.pumpAndSettle();

      final stats = find.byType(OrangeHeroStat);
      expect(stats, findsNWidgets(3));
      final colSets = tester.getSize(stats.at(0));
      final colTraining = tester.getSize(stats.at(1));
      final colEffort = tester.getSize(stats.at(2));
      // With equal 3 columns (100.6 dp each), effort wraps in Inter 13px.
      // Content-aware columns give the third column more room than the first.
      expect(colEffort.width, greaterThan(colSets.width));
      expect(colEffort.width, greaterThanOrEqualTo(112.0));
      expect(colTraining.width, greaterThanOrEqualTo(60.0));
    },
  );

  testWidgets(
    'lift detail hero stats keep enough room for most volume column',
    (tester) async {
      await pumpAtScale(
        tester,
        const LiftDetailScreen(exerciseId: 'ex-1', exerciseName: 'Bench press'),
        width: 390,
        height: 844,
        overrides: [
          liftsClockProvider.overrideWithValue(() => today),
          liftRepositoryProvider.overrideWithValue(_FakeLiftRepo(liftPoints)),
        ],
      );
      await tester.pumpAndSettle();

      final liftStats = find.byType(OrangeHeroStat);
      expect(liftStats, findsNWidgets(3));
      final mostVolSize = tester.getSize(liftStats.at(1));
      expect(mostVolSize.width, greaterThanOrEqualTo(96.0));
    },
  );

  testWidgets('LiftDetailScreen and PastWorkoutScreen expose key semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();

    await pumpAtScale(
      tester,
      const LiftDetailScreen(exerciseId: 'ex-1', exerciseName: 'Bench press'),
      width: 390,
      height: 844,
      overrides: [
        liftsClockProvider.overrideWithValue(() => today),
        liftRepositoryProvider.overrideWithValue(_FakeLiftRepo(liftPoints)),
      ],
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.text('12 weeks')).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      tester.getSemantics(find.text('4 weeks')).flagsCollection.isSelected,
      isNot(Tristate.isTrue),
    );
    expect(
      find.bySemanticsLabel(RegExp('Heaviest weight.*2 sessions')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('Volume.*2 sessions')), findsOneWidget);

    await tester.tap(find.text('4 weeks'));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.text('4 weeks')).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      tester.getSemantics(find.text('12 weeks')).flagsCollection.isSelected,
      isNot(Tristate.isTrue),
    );
    handle.dispose();
  });
}
